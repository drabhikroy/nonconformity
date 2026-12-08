# dom_fixture.R
# Prints, as one JSON object, what the browser suite needs from the R side:
# the Show me parts and a real review payload built the way the server
# builds it, so the browser code is driven by what the server actually
# sends rather than by a hand written stand in that could drift from it.
suppressMessages({
  library(shiny); library(jsonlite)
  for (f in c("info", "engine", "samples", "formats", "prose", "appearance", "show_me")) source(file.path("R", paste0(f, ".R")))
})
res <- analyze_series(sample_server_load())
ev <- match_known(event_agreement(res), res$series, SAMPLES$server$known, 3600)
s <- res$series; m <- res$meta
events <- lapply(seq_len(nrow(ev)), function(i) {
  e <- ev[i, ]
  list(id = e$id, type = e$type, direction = e$direction, title = event_title(e$type, e$direction),
       when = fmt_stamp(s$stamp[e$peak], m$cadence), when_full = fmt_stamp(s$stamp[e$peak], m$cadence),
       start_t = as.numeric(s$stamp[e$start]) * 1000, end_t = as.numeric(s$stamp[e$end]) * 1000,
       peak_t = as.numeric(s$stamp[e$peak]) * 1000, value = s$value[e$peak], expected = s$expected[e$peak],
       size = e$size, size_text = paste0(fmt_mult(e$size), "x"), len = e$len, weight = e$weight, levels_text = "",
       prose = event_prose(e, s, m), agree_text = agreement_prose(e, m), rating = e$rating,
       observed_text = fmt_num(s$value[e$peak]), expected_text = fmt_num(s$expected[e$peak]),
       before_text = fmt_num(e$before_level), after_text = fmt_num(e$after_level),
       seen_n = e$seen_n, seen_of = e$seen_of, margin_text = paste0(fmt_mult(e$margin), "x"),
       holds = if (is.na(e$holds)) NULL else isTRUE(e$holds),
       methods = lapply(METHODS$label, function(l) list(label = l, seen = TRUE)), known = e$known, snippet = event_snippet(s, e))
})
# One event title carries markup, to prove it reaches the page as text.
events[[1]]$title <- "<img src=x onerror=alert(1)>"
payload <- list(
  series = data.frame(stamp = format(s$stamp, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), value = s$value,
                      lo = s$lo, hi = s$hi, trend = s$trend, gap = s$gap_before),
  events = events,
  known = list(list(start_t = as.numeric(SAMPLES$server$known$start) * 1000, label = "<b>deploy</b>", when = "Jun 02")),
  decisions = setNames(list(), character(0)), model_notes = setNames(list(), character(0)),
  model = list(ready = TRUE), meta = list(file_base = "server-load", name = "Server load", summary = overall_prose(res), method = "seasonal"))
parts <- lapply(SHOW_ME_PARTS, function(p) list(label = p$label, tab = if (is.na(p$view)) NULL else p$view,
                                                selector = p$selector, text = p$text, press = isTRUE(p$press)))
cat(toJSON(list(payload = payload, parts = parts), auto_unbox = TRUE, null = "null", digits = NA))
