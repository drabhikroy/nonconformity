# test_engine.R
# The detection engine, checked against expected values taken from how the
# data were built or from hand arithmetic, never from running the code first.
# Each sample plants events at known readings, so these checks assert that
# every planted event is found, in the right place and the right direction,
# and that quiet data stays quiet at the rate the chance check predicts.

suppressPackageStartupMessages(library(shiny))
for (f in c("info", "engine", "samples", "formats", "prose", "appearance", "export")) {
  source(file.path("R", paste0(f, ".R")))
}

ok <- 0; bad <- 0
check <- function(label, cond) {
  if (isTRUE(cond)) { ok <<- ok + 1; cat("ok    ", label, "\n", sep = "") }
  else { bad <<- bad + 1; cat("FAIL  ", label, "\n", sep = "") }
}
utc <- function(x) as.POSIXct(x, tz = "UTC")
has <- function(ev, type, at, slack = 2) any(ev$type == type & abs(ev$peak - at) <= slack)

# Cadence ----
check("hourly data read as hourly", infer_cadence(sample_server_load()$stamp)$label == "hourly")
check("five minute data read as five minute", infer_cadence(sample_latency()$stamp)$every == "every 5 minutes")
check("daily data read as daily", infer_cadence(sample_transactions()$stamp)$label == "daily")
months <- seq(utc("2015-01-01"), by = "month", length.out = 60)
check("calendar months read as monthly despite uneven lengths", infer_cadence(months)$label == "monthly")
check("a monthly series sits on a whole number grid", identical(grid_index(months, infer_cadence(months)), 0:59))
jitter <- utc("2026-01-01") + cumsum(runif(200, 100, 5000))
check("wandering clock read as irregular", !infer_cadence(jitter)$regular)

# Cycles in calendar time ----
five <- infer_cadence(sample_latency()$stamp)
check("a day is 288 readings taken every five minutes", cycle_length(five, "day") == 288L)
check("a week is 2016 readings taken every five minutes", cycle_length(five, "week") == 2016L)
check("a day does not fit readings taken every seven minutes",
      is.na(cycle_length(infer_cadence(utc("2026-01-01") + 420 * 0:999), "day")))
check("a year is 12 monthly readings", cycle_length(infer_cadence(months), "year") == 12L)
short <- choose_periods(infer_cadence(sample_sensor()$stamp), "dayweek", 504)
check("a weekly cycle is refused with fewer than four weeks, and the reason is given",
      identical(short$periods, 24L) && any(grepl("four full repeats", short$notes)))

# Samples: every planted event found, and nothing else ----
r1 <- analyze_series(sample_server_load()); e1 <- r1$events
check("server: one hour surge found as a spike at reading 300", has(e1, "spike", 300, 0))
check("server: seven hour outage found as a low stretch over readings 520 to 526",
      any(e1$type == "run" & e1$direction == "below" & e1$start <= 526 & e1$end >= 520))
check("server: new capacity found as an upward shift at reading 720", has(e1, "shift", 720) &&
        e1$direction[e1$type == "shift"][1] == "above")
check("server: at most one event beyond the three planted", nrow(e1) <= 4)

r2 <- analyze_series(sample_transactions()); e2 <- r2$events
check("transactions: outage found as a dip at day 178", has(e2, "dip", 178, 0))
check("transactions: launch found as a shift at day 365", has(e2, "shift", 365))
check("transactions: promotion found as a spike at day 540", has(e2, "spike", 540, 0))
check("transactions: nothing else flagged", nrow(e2) == 3)

r3 <- analyze_series(sample_sensor()); e3 <- r3$events
check("sensor: cooling fault found as a high stretch", any(e3$type == "run" & e3$direction == "above" &
                                                          e3$start <= 230 & e3$end >= 200))
check("sensor: six missing readings counted", r3$meta$missing == 6 && r3$meta$longest_gap == 6)
check("sensor: nothing else flagged", nrow(e3) == 2)

r4 <- analyze_series(sample_latency()); e4 <- r4$events
check("latency: daily and weekly rhythms removed", identical(r4$meta$cycles, c("day", "week")))
check("latency: slow afternoon found as a high stretch", any(e4$type == "run" & e4$start <= 6661 & e4$end >= 6650))
check("latency: single slow request found as a spike", has(e4, "spike", 8100, 0))
check("latency: cache change in the final week found as a downward shift", has(e4, "shift", 9000))
check("latency: nothing else flagged", nrow(e4) == 3)

# Validity against the failures that motivated the rewrite ----
set.seed(21)
st5 <- utc("2026-03-02") + 300 * (0:(288 * 14 - 1))
lt <- as.POSIXlt(st5)
v5 <- 100 + 40 * sin(2 * pi * (lt$hour * 60 + lt$min) / 1440) + rnorm(length(st5), 0, 3)
v5[2000] <- v5[2000] + 30
r5 <- analyze_series(data.frame(stamp = st5, value = v5))
check("five minute data: usual variation measured near the true noise of 3",
      abs(r5$meta$scale - 3) < 0.4)
check("five minute data: a ten times spike is found", has(r5$events, "spike", 2000, 0))

sth <- utc("2026-03-02") + 3600 * (0:(24 * 42 - 1))
vh <- 100 + 40 * sin(2 * pi * (0:(length(sth) - 1)) / 24) + rnorm(length(sth), 0, 3)
vh[500] <- vh[500] + 25
keep <- sort(c(500, sample(setdiff(seq_along(sth), 500), round(0.85 * length(sth)))))
rg <- analyze_series(data.frame(stamp = sth[keep], value = vh[keep]))
check("missing readings do not knock the rhythm out of phase", abs(rg$meta$scale - 3) < 0.5)
check("missing readings do not hide an eight times spike",
      any(rg$events$type == "spike" & rg$series$stamp[rg$events$peak] == sth[500]))

alt <- find_point_events(c(0, 0, 2, -2, 2, 0, 0))
check("readings that swing from side to side stay separate events", nrow(alt) == 3 && !any(alt$type == "run"))
same <- find_point_events(c(0, 1.5, 2, 1.2, 0))
check("three readings on one side make one sustained stretch", nrow(same) == 1 && same$type == "run")

# Methods ----
for (key in METHODS$key) {
  for (nm in names(SAMPLES)) {
    r <- analyze_series(SAMPLES[[nm]]$make(), method = key)
    s <- r$series
    outside <- s$value > s$hi | s$value < s$lo
    flagged <- rep(FALSE, nrow(s))
    for (i in seq_len(nrow(r$events))) if (r$events$type[i] != "shift") flagged[r$events$start[i]:r$events$end[i]] <- TRUE
    check(sprintf("%s on %s: the band on the chart agrees with every flag", key, nm), sum(xor(flagged, outside)) == 0)
  }
}
fb <- analyze_series(sample_server_load(), method = "not_a_method")
check("an unknown method falls back and is reported under its own name",
      fb$meta$method == "resistant" && fb$meta$method_label == "Resistant seasonal")
stl_short <- analyze_series(data.frame(stamp = utc("2026-01-01") + 3600 * 0:40, value = rnorm(41)), method = "stl")
check("seasonal decomposition without a cycle says it handed the run over",
      stl_short$meta$method == "resistant" && grepl("resistant seasonal method instead", stl_short$meta$fallback))
loose <- analyze_series(sample_server_load(), sens = 3)
tight <- analyze_series(sample_server_load(), sens = 6)
check("a lower sensitivity finds at least as many events", nrow(loose$events) >= nrow(tight$events))
check("an event keeps its id when the sensitivity changes",
      length(intersect(loose$events$id, tight$events$id)) >= 2)
check("event ids hold only letters, digits, and hyphens", all(grepl("^[a-z0-9-]+$", loose$events$id)))

# Chance check ----
set.seed(8)
flags <- 0; predicted <- 0
for (rep in 1:6) {
  quiet <- data.frame(stamp = sth, value = 100 + 40 * sin(2 * pi * (0:(length(sth) - 1)) / 24) + rnorm(length(sth), 0, 3))
  rq3 <- analyze_series(quiet, sens = 3)
  flags <- flags + sum(rq3$events$len)
  predicted <- predicted + chance_check(rq3, 2)$mean
}
check(sprintf("the chance check predicts quiet data within a factor of two (%.1f flagged, %.1f predicted)", flags, predicted),
      flags <= 2 * predicted + 3 && predicted <= 2 * flags + 3)
before <- .Random.seed
invisible(chance_check(r1, 1))
check("the chance check leaves the caller's random state alone", identical(before, .Random.seed))

# Agreement ----
a1 <- event_agreement(r1)
check("agreement rates the planted surge strong", a1$rating[a1$type == "spike" & a1$peak == 300] == "strong")
check("a planted level shift holds at twice the shift caution", isTRUE(a1$holds[a1$type == "shift"][1]))
check("every agreement names how many methods could run", all(a1$seen_of >= 2 & a1$seen_n >= 1))

# Known events ----
k <- match_known(a1, r1$series, SAMPLES$server$known, r1$meta$cadence$step)
check("the added servers label the level shift", k$known[k$type == "shift"] == "Two servers added")
check("a known event labels nothing it does not touch", all(k$known[k$type != "shift"] == ""))

# Reading files ----
tmp <- tempfile(fileext = ".csv")
writeLines(c("when,amount,host", "06/01/2026 00:00,\"1,234.5\",a", "06/01/2026 01:00,$1200,a",
             "06/01/2026 02:00,oops,a", paste0("06/01/2026 ", sprintf("%02d", 3:14), ":00,1000,a")), tmp)
rt <- read_table_file(tmp, "x.csv")
g <- guess_columns(rt$df)
check("time and value columns guessed from names and content", g$time_pick == "when" && g$value_pick == "amount")
b <- build_series(rt$df, "when", "amount")
check("thousands separators and currency signs read as numbers", isTRUE(b$ok) && b$df$value[1] == 1234.5 && b$df$value[2] == 1200)
check("a reading that is not a number is left out and counted", b$check$bad_value == 1)
check("slash dates read month first and flagged as readable either way", b$check$time_how == "month_first" && b$check$ambiguous)
check("day first dates read day first", parse_times(c("25/12/2025", "31/01/2026"))$how == "day_first")
check("seconds since 1970 read as times", format(parse_times(c(1.7e9, 1.7e9 + 60))$t[1], tz = "UTC") == "2023-11-14 22:13:20")
check("R data files are refused", !read_table_file(tmp, "x.rds")$ok)
dup <- data.frame(stamp = c("2026-01-01 00:00", "2026-01-01 00:00", paste0("2026-01-01 ", sprintf("%02d", 1:12), ":00")),
                  value = c(2, 4, rep(1, 12)))
check("shared times averaged when asked", build_series(dup, "stamp", "value", duplicates = "mean")$df$value[1] == 3)
check("shared times added when asked", build_series(dup, "stamp", "value", duplicates = "sum")$df$value[1] == 6)
check("shared times keep the first by default", build_series(dup, "stamp", "value")$df$value[1] == 2)

# Exports ----
check("a cell starting with = is kept as text", csv_safe("=HYPERLINK(1)") == "'=HYPERLINK(1)")
check("plain text passes through the CSV guard", csv_safe("deploy") == "deploy")
script <- build_r_script(r1$meta, "evil\"); system(\"echo pwned\"); (\"")
check("a hostile source name stays inside a comment", !any(grepl("^system|^\\s*system\\(", script)))
dir <- tempfile("script"); dir.create(dir)
writeLines(script, file.path(dir, "rerun.R"))
utils::write.csv(clean_series_table(r1), file.path(dir, "series.csv"), row.names = FALSE)
old <- setwd(dir); out <- suppressWarnings(system2("Rscript", c("--vanilla", "rerun.R"), stdout = TRUE, stderr = TRUE)); setwd(old)
check("the exported script runs in plain R and finds the same events",
      is.null(attr(out, "status")) && all(vapply(r1$events$id, function(i) any(grepl(i, out, fixed = TRUE)), logical(1))))

decisions <- list()
decisions[[r1$events$id[1]]] <- list(status = "confirmed", note = "<script>alert(1)</script>")
known <- data.frame(start = utc("2026-06-02 23:00"), end = as.POSIXct(NA), label = "<img src=x onerror=alert(1)>")
rr <- r1; rr$events <- match_known(event_agreement(r1), r1$series, known, 3600)
html <- build_report(rr, rr$events, decisions, list(), known, "<b>file</b>", "ok", "chance", "summary")
check("the report escapes notes, labels, and file names",
      !grepl("<script>alert", html, fixed = TRUE) && !grepl("<img src=x", html, fixed = TRUE) && grepl("&lt;script&gt;", html, fixed = TRUE))
check("the report asks no other server for anything", !grepl("(src|href|url)\\s*[=(]\\s*[\"']?https?://", html))

# Saved reviews ----
rec <- review_record(list(kind = "sample", sample = "server", name = "Server load"), "fp", list(),
                     list(method = "stl", sens = 3.5, penalty = 12, cycle = "day"), SAMPLES$server$known,
                     setNames(list(list(status = "dismissed", note = "noise"),
                                   list(status = "owned", note = "x"),
                                   list(status = "confirmed", note = "x")),
                              c(r1$events$id[1], r1$events$id[2], "../../etc")), list())
path <- tempfile(fileext = ".json")
jsonlite::write_json(rec, path, auto_unbox = TRUE, null = "null")
back <- read_review_file(path)
check("a saved review comes back with its settings", back$ok && back$settings$method == "stl" && back$settings$sens == 3.5)
check("a saved review keeps valid decisions", identical(back$decisions[[r1$events$id[1]]]$status, "dismissed"))
check("a saved review drops unknown statuses and malformed ids", length(back$decisions) == 1)
check("a saved review brings its known events back", nrow(back$known) == 1 && back$known$label == "Two servers added")
writeLines('{"app": "Something else"}', path)
check("a file from another app is refused", !read_review_file(path)$ok)

# Prose ----
check("the summary names the cadence and the count", grepl("1,008 readings taken every hour", overall_prose(r1)))
check("every event has a sentence", all(vapply(seq_len(nrow(a1)), function(i) nchar(event_prose(a1[i, ], r1$series, r1$meta)) > 60, logical(1))))
check("durations read in the largest sensible unit", fmt_duration(6 * 3600) == "6 hours" && fmt_duration(90) == "1.5 minutes")

cat(sprintf("\nEngine: %d passed, %d failed\n", ok, bad))
if (bad > 0) quit(status = 1)
