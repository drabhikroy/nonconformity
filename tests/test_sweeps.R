# test_sweeps.R
# The writing rules, enforced as a build gate. The house standards (no em or
# en dashes, no contractions, no blocked words, American spelling) come from
# house-standards/, the copy every app carries, with this app's settings in
# standards.config.json. They are applied to every source and document and
# to the sentences the app assembles at run time, which matter most, since a
# sentence built at run time is the one a reviewer reads.

suppressPackageStartupMessages(library(shiny))
fails <- 0
report <- function(label, hits) {
  if (length(hits) > 0) {
    fails <<- fails + length(hits)
    cat(sprintf("FAIL  %s:\n", label))
    for (h in hits) cat("      ", h, "\n")
  } else {
    cat(sprintf("ok    %s\n", label))
  }
}

house_standards <- function(root = ".", config = NULL) {
  args <- c("house-standards/standards.py", "--root", root)
  if (!is.null(config)) args <- c(args, "--config", config)
  out <- suppressWarnings(system2("python3", args, stdout = TRUE, stderr = TRUE))
  status <- attr(out, "status")
  if (!is.null(status) && status > 1) return(c("house-standards runner failed", out))
  out[!grepl("^[0-9]+ findings?$", out)]
}

report("house writing standards in every file", house_standards())

# Comment density, per source file, held to the ten to twenty five percent
# range CONTRIBUTING sets. A comment line counts only if it carries words.
# Files that are mostly words a reader sees, such as Help and the Start
# screen, explain themselves and are not held to the range.
src_files <- c("app.R", list.files("R", pattern = "[.]R$", full.names = TRUE),
               file.path("www", c("ui.js", "chart.js", "review.js", "tour.js", "guide.js")))
content_files <- c("R/help.R", "R/start.R", "R/show_me.R", "R/info.R", "R/samples.R")
density_hits <- character(0)
for (f in setdiff(src_files, content_files)) {
  lines <- readLines(f, warn = FALSE)
  body <- lines[nzchar(trimws(lines))]
  if (grepl("[.]R$", f)) {
    is_comment <- grepl("^\\s*#", body)
  } else {
    # A JavaScript comment is a line starting with two slashes, or any line
    # inside a block comment, whose inner lines may start with anything.
    inside <- FALSE
    is_comment <- logical(length(body))
    for (i in seq_along(body)) {
      ln <- trimws(body[i])
      if (inside) { is_comment[i] <- TRUE; if (grepl("[*]/", ln)) inside <- FALSE; next }
      if (startsWith(ln, "//")) { is_comment[i] <- TRUE; next }
      if (startsWith(ln, "/*")) { is_comment[i] <- TRUE; inside <- !grepl("[*]/", ln) }
    }
  }
  wordy <- is_comment & grepl("[A-Za-z]{2,}", body) & !grepl("Required Notice|PolyForm Noncommercial", body)
  if (sum(!is_comment) < 25) next
  share <- sum(wordy) / sum(!is_comment | wordy)
  if (share < 0.10 || share > 0.25) density_hits <- c(density_hits, sprintf("%s at %.0f percent", f, 100 * share))
}
report("comment density between ten and twenty five percent", density_hits)

# Run time prose. Every sentence the engine can produce for the samples, at
# two sensitivities and under every method, is written out and swept too.
for (f in c("info", "engine", "samples", "formats", "prose", "appearance", "export")) source(file.path("R", paste0(f, ".R")))
prose <- character(0)
for (key in names(SAMPLES)) for (method in METHODS$key) for (sens in c(3, 4.5)) {
  res <- analyze_series(SAMPLES[[key]]$make(), sens = sens, method = method)
  ev <- match_known(event_agreement(res), res$series, SAMPLES[[key]]$known, res$meta$cadence$step)
  prose <- c(prose, overall_prose(res), data_check_lines(NULL, res$meta),
             chance_prose(list(reps = 3, mean = 2.4), res$meta$n), chance_prose(list(reps = 1, mean = 0), res$meta$n))
  for (i in seq_len(nrow(ev))) prose <- c(prose, event_prose(ev[i, ], res$series, res$meta), agreement_prose(ev[i, ], res$meta),
                                          event_title(ev$type[i], ev$direction[i]))
}
check <- list(bad_time = 3, bad_value = 1, shared = 2, duplicates = "mean", time_how = "day_first", ambiguous = TRUE,
              split_col = "host", split_value = "web-1")
prose <- c(prose, data_check_lines(check, analyze_series(sample_sensor())$meta))
dir <- tempfile("prose"); dir.create(dir)
writeLines(unique(prose), file.path(dir, "runtime.txt"))
writeLines('{"extensions": [".txt"]}', file.path(dir, "config.json"))
report(sprintf("house writing standards in %d run time sentences", length(unique(prose))),
       house_standards(dir, file.path(dir, "config.json")))

cat(sprintf("\nSweeps: %d failures\n", fails))
if (fails > 0) quit(status = 1)
