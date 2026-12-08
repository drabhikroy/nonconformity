# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# formats.R
# Reading a file into a table, finding which columns hold times and which
# hold numbers, and turning the chosen pair into a clean series. Every step
# reports what it did, because a reviewer needs to know that rows were left
# out before trusting a count of events.

# The file types the app reads and the package each needs. Excel, SPSS, and
# Stata readers are optional; a missing one is named in plain words. R data
# files are refused outright, since opening one can run code it carries.
FILE_TYPES <- list(
  csv = list(label = "CSV", pkg = NULL), tsv = list(label = "Tab separated", pkg = NULL),
  txt = list(label = "Tab separated", pkg = NULL),
  xlsx = list(label = "Excel", pkg = "readxl"), xls = list(label = "Excel", pkg = "readxl"),
  sav = list(label = "SPSS", pkg = "haven"), dta = list(label = "Stata", pkg = "haven"))

file_accept <- function() c(paste0(".", names(FILE_TYPES)), "text/csv")

read_table_file <- function(path, name = basename(path)) {
  ext <- tolower(tools::file_ext(name))
  if (ext %in% c("rds", "rdata", "rda")) {
    return(list(ok = FALSE, why = "R data files can carry code that runs when they are opened, so they are not read. Save the data as a CSV and load that instead."))
  }
  spec <- FILE_TYPES[[ext]]
  if (is.null(spec)) {
    return(list(ok = FALSE, why = sprintf("Files ending in .%s are not read. CSV, tab separated, Excel, SPSS, and Stata files are.", ext)))
  }
  if (!is.null(spec$pkg) && !requireNamespace(spec$pkg, quietly = TRUE)) {
    return(list(ok = FALSE, why = sprintf("Reading %s files needs the %s package. Run install.packages(\"%s\") in R, or save the file as a CSV.",
                                          spec$label, spec$pkg, spec$pkg)))
  }
  df <- tryCatch(switch(ext,
    csv = utils::read.csv(path, check.names = FALSE, stringsAsFactors = FALSE, strip.white = TRUE,
                          na.strings = c("", "NA", "N/A", "null", "NULL"), fileEncoding = "UTF-8-BOM"),
    tsv = , txt = utils::read.delim(path, check.names = FALSE, stringsAsFactors = FALSE,
                                    strip.white = TRUE, na.strings = c("", "NA", "N/A", "null", "NULL")),
    xlsx = , xls = as.data.frame(readxl::read_excel(path, guess_max = 10000)),
    sav = as.data.frame(haven::zap_labels(haven::read_sav(path))),
    dta = as.data.frame(haven::zap_labels(haven::read_dta(path)))),
    error = function(e) NULL, warning = function(w) {
      # A warning from the CSV reader usually means a ragged row; read again
      # quietly and let the row counts in the data check speak for it.
      tryCatch(suppressWarnings(utils::read.csv(path, check.names = FALSE, stringsAsFactors = FALSE)),
               error = function(e) NULL)
    })
  if (is.null(df) || !is.data.frame(df) || ncol(df) == 0) {
    return(list(ok = FALSE, why = sprintf("The file could not be read as %s.", spec$label)))
  }
  if (nrow(df) < 10) {
    return(list(ok = FALSE, why = "The file has fewer than ten rows, and at least ten readings are needed."))
  }
  # Names are made unique and nonempty, because the column picker and the
  # exported script both refer to columns by name.
  nm <- names(df)
  nm[is.na(nm) | !nzchar(trimws(nm))] <- paste0("column_", which(is.na(nm) | !nzchar(trimws(nm))))
  names(df) <- make.unique(trimws(nm))
  list(ok = TRUE, df = df, kind = spec$label)
}

# Times ----
# Times are read in UTC as written, so a file kept in local time keeps its
# own clock. ISO dates are tried first. Dates with slashes are tried month
# first and then day first, and the reader keeps whichever reads the most
# rows, saying which it chose and whether the column could be read either way.

TIME_ORDERS <- list(
  iso = c("Ymd HMSz", "Ymd HMS", "Ymd HM", "Ymd H", "Ymd"),
  month_first = c("mdY HMS", "mdY HM", "mdY IMS p", "mdY IM p", "mdY"),
  day_first = c("dmY HMS", "dmY HM", "dmY"))

parse_times <- function(x) {
  n <- length(x)
  if (inherits(x, "POSIXt")) return(list(t = as.POSIXct(as.numeric(as.POSIXct(x)), origin = "1970-01-01", tz = "UTC"), how = "date and time"))
  if (inherits(x, "Date")) return(list(t = as.POSIXct(x, tz = "UTC"), how = "date"))
  if (is.numeric(x)) {
    v <- x[is.finite(x)]
    if (!length(v)) return(list(t = as.POSIXct(rep(NA_real_, n), origin = "1970-01-01", tz = "UTC"), how = NA))
    # Seconds or milliseconds since 1970, within the years 1973 to 2096.
    if (all(v > 1e8 & v < 4e9)) return(list(t = as.POSIXct(x, origin = "1970-01-01", tz = "UTC"), how = "seconds since 1970"))
    if (all(v > 1e11 & v < 4e12)) return(list(t = as.POSIXct(x / 1000, origin = "1970-01-01", tz = "UTC"), how = "milliseconds since 1970"))
    return(list(t = as.POSIXct(rep(NA_real_, n), origin = "1970-01-01", tz = "UTC"), how = NA))
  }
  s <- trimws(as.character(x))
  s[!nzchar(s)] <- NA
  present <- sum(!is.na(s))
  best <- NULL; best_n <- -1; best_how <- NA; counts <- c()
  for (how in names(TIME_ORDERS)) {
    t <- suppressWarnings(lubridate::parse_date_time(s, orders = TIME_ORDERS[[how]], tz = "UTC",
                                                     exact = FALSE, quiet = TRUE))
    got <- sum(!is.na(t))
    counts[how] <- got
    if (got > best_n) { best <- t; best_n <- got; best_how <- how }
  }
  ambiguous <- best_how %in% c("month_first", "day_first") &&
    present > 0 && counts[["month_first"]] == present && counts[["day_first"]] == present
  list(t = best, how = best_how, ambiguous = ambiguous)
}

# Numbers ----
# Readings written with thousands separators, a currency sign, or a percent
# sign are read as the number they show. Anything else that is not a number
# is left out and counted.
parse_values <- function(x) {
  if (is.numeric(x)) return(as.numeric(x))
  if (is.logical(x)) return(rep(NA_real_, length(x)))
  s <- trimws(as.character(x))
  s <- gsub("^[$€£¥]|%$", "", s)
  grouped <- grepl("^-?[0-9]{1,3}(,[0-9]{3})+(\\.[0-9]+)?$", s)
  s[grouped] <- gsub(",", "", s[grouped], fixed = TRUE)
  suppressWarnings(as.numeric(s))
}

# Column guesses ----
# A time column is one whose values read as times in nine rows out of ten.
# A value column is numeric, or reads as numbers just as often. A split
# column holds text with a few repeating labels, such as host or sensor
# names, and lets one file carry several series.

TIME_HINTS <- c("stamp", "timestamp", "time", "date", "datetime", "ds", "when", "period")
VALUE_HINTS <- c("value", "y", "count", "load", "amount", "measure", "reading", "total")

guess_columns <- function(df) {
  nm <- names(df)
  sample_rows <- seq_len(min(nrow(df), 2000))
  is_time <- vapply(nm, function(c) {
    x <- df[[c]][sample_rows]
    if (is.numeric(x) && !tolower(c) %in% TIME_HINTS) return(FALSE)
    p <- parse_times(x)
    ok <- sum(!is.na(p$t)); have <- sum(!is.na(x) & nzchar(trimws(as.character(x))))
    have > 0 && ok / have >= 0.9
  }, logical(1))
  is_value <- vapply(nm, function(c) {
    x <- df[[c]][sample_rows]
    v <- parse_values(x)
    have <- sum(!is.na(x) & nzchar(trimws(as.character(x))))
    have > 0 && sum(is.finite(v)) / have >= 0.9 && !is_time[[c]]
  }, logical(1))
  is_split <- vapply(nm, function(c) {
    x <- df[[c]]
    if (!(is.character(x) || is.factor(x)) || is_time[[c]]) return(FALSE)
    k <- length(unique(stats::na.omit(x)))
    k >= 2 && k <= 200 && k < nrow(df) / 5
  }, logical(1))
  pick <- function(cands, hints) {
    if (!length(cands)) return(NA_character_)
    hit <- cands[tolower(cands) %in% hints]
    if (length(hit)) hit[1] else cands[1]
  }
  list(time = nm[is_time], value = nm[is_value], split = nm[is_split],
       time_pick = pick(nm[is_time], TIME_HINTS), value_pick = pick(nm[is_value], VALUE_HINTS))
}

# Building the series ----
# Readings that share a time are combined by the rule the reader picks:
# keep the first, average them, or add them, the last suiting counts
# logged one row per occurrence.

DUPLICATE_RULES <- c("Keep the first" = "first", "Average them" = "mean", "Add them" = "sum")

build_series <- function(df, time_col, value_col, split_col = NA, split_value = NA,
                         duplicates = "first") {
  if (!time_col %in% names(df) || !value_col %in% names(df)) {
    return(list(ok = FALSE, why = "Pick a time column and a value column from the file."))
  }
  if (identical(time_col, value_col)) {
    return(list(ok = FALSE, why = "The time and the value must come from two different columns."))
  }
  rows_in <- nrow(df)
  if (!is.na(split_col) && nzchar(split_col) && split_col %in% names(df)) {
    df <- df[!is.na(df[[split_col]]) & as.character(df[[split_col]]) == as.character(split_value), , drop = FALSE]
  } else split_col <- NA
  rows_series <- nrow(df)
  pt <- parse_times(df[[time_col]])
  value <- parse_values(df[[value_col]])
  bad_time <- is.na(pt$t)
  bad_value <- !bad_time & !is.finite(value)
  s <- data.frame(stamp = pt$t, value = value)[!bad_time & !bad_value, , drop = FALSE]
  shared <- 0L
  if (nrow(s) > 0 && anyDuplicated(s$stamp)) {
    before <- nrow(s)
    rule <- if (duplicates %in% DUPLICATE_RULES) duplicates else "first"
    if (rule == "first") {
      s <- s[!duplicated(s$stamp), , drop = FALSE]
    } else {
      f <- if (rule == "mean") mean else sum
      agg <- tapply(s$value, as.numeric(s$stamp), f)
      s <- data.frame(stamp = as.POSIXct(as.numeric(names(agg)), origin = "1970-01-01", tz = "UTC"),
                      value = as.numeric(agg))
    }
    shared <- before - nrow(s)
  }
  s <- s[order(s$stamp), , drop = FALSE]
  rownames(s) <- NULL
  if (nrow(s) < 10) {
    return(list(ok = FALSE, why = sprintf(
      "Only %d readings had both a readable time and a number. At least ten are needed.", nrow(s))))
  }
  if (nrow(s) > MAX_READINGS) {
    return(list(ok = FALSE, why = sprintf(
      "This series has %s readings, and the app reads up to %s at once. Averaging to a coarser step, such as hourly instead of every minute, keeps the shape and fits.",
      format(nrow(s), big.mark = ","), format(MAX_READINGS, big.mark = ","))))
  }
  list(ok = TRUE, df = s,
       check = list(rows_in = rows_in, rows_series = rows_series,
                    bad_time = sum(bad_time), bad_value = sum(bad_value), shared = shared,
                    duplicates = duplicates, time_how = pt$how, ambiguous = isTRUE(pt$ambiguous),
                    split_col = split_col, split_value = split_value))
}

# A fingerprint of a series, saved with a review so a review reopened later
# can say whether it is meeting the same data it was written about.
series_fingerprint <- function(df) {
  sprintf("%d|%s|%s|%.6g", nrow(df), format(min(df$stamp), "%Y%m%d%H%M%S"),
          format(max(df$stamp), "%Y%m%d%H%M%S"), sum(df$value))
}

# A short stretch of the series around one event, for the close up chart
# in the focus card and the small preview in the queue. The stretch spans
# the event and three times its length either side, at least two dozen
# readings, thinned to about 160 points so a long run stays light.
event_snippet <- function(s, e) {
  pad <- max(24L, 3L * e$len, if (e$type == "shift") 48L else 0L)
  idx <- max(1L, e$start - pad):min(nrow(s), e$end + pad)
  if (length(idx) > 160) idx <- unique(c(round(seq(min(idx), max(idx), length.out = 160)), e$start:e$end, e$peak))
  idx <- sort(unique(idx))
  list(t = as.numeric(s$stamp[idx]) * 1000, v = s$value[idx], lo = s$lo[idx], hi = s$hi[idx],
       gap = s$gap_before[idx])
}
