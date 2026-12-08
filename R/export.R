# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# export.R
# Everything a finished review can become and be carried away: a report for
# readers, the events as a table, the clean series, an R script that reruns
# the analysis without this app, and a saved review to open again later.
#
# Text a reader typed, column names from their file, and anything a model
# wrote all reach these files, so each format gets the escaping it needs:
# HTML escaping in the report, a guard against spreadsheet formulas in the
# CSV, R string escaping in the script, and JSON encoding in the review.

STATUS_WORDS <- c(new = "Not yet reviewed", confirmed = "Confirmed", expected = "Expected",
                  dismissed = "Dismissed")

decision_of <- function(decisions, id) {
  d <- decisions[[id]]
  if (is.null(d)) list(status = "new", note = "") else d
}

# A cell that starts with =, +, -, @, a tab, or a return is run as a formula
# by spreadsheet programs. Such text is prefixed with an apostrophe, which
# the spreadsheet shows as plain text. Negative numbers are numeric columns
# and never pass through here.
csv_safe <- function(x) {
  x <- as.character(x)
  x[is.na(x)] <- ""
  risky <- grepl("^[=+@\t\r-]", x)
  x[risky] <- paste0("'", x[risky])
  x
}

events_table <- function(res, ev, decisions, model_notes = list()) {
  if (nrow(ev) == 0) return(data.frame(note = "No events at these settings."))
  s <- res$series
  iso <- function(t) format(t, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  data.frame(
    id = ev$id,
    kind = ev$type,
    title = event_title(ev$type, ev$direction),
    start = iso(s$stamp[ev$start]), end = iso(s$stamp[ev$end]), peak = iso(s$stamp[ev$peak]),
    readings = ev$len,
    observed = s$value[ev$peak], expected = s$expected[ev$peak],
    times_usual_variation = round(ev$size, 3),
    level_before = round(ev$before_level, 6), level_after = round(ev$after_level, 6),
    agreement = ev$rating, methods_seeing_it = ev$seen_n, methods_run = ev$seen_of,
    known_event = csv_safe(ev$known),
    decision = vapply(ev$id, function(i) STATUS_WORDS[[decision_of(decisions, i)$status]], ""),
    note = csv_safe(vapply(ev$id, function(i) decision_of(decisions, i)$note, "")),
    model_note = csv_safe(vapply(ev$id, function(i) model_notes[[i]]$text %||% "", "")),
    stringsAsFactors = FALSE, check.names = FALSE)
}

clean_series_table <- function(res) {
  data.frame(stamp = format(res$series$stamp, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
             value = res$series$value)
}

# The script ----
# The detection code is copied out of R/engine.R word for word, so the
# script runs exactly what the app ran. Settings pass through rq() and rn(),
# which write a value as an escaped string literal or a plain finite number,
# so nothing in a file name or a setting can become a command.

rq <- function(x) encodeString(as.character(x), quote = '"')
rn <- function(x) {
  v <- suppressWarnings(as.numeric(x))
  if (length(v) != 1 || !is.finite(v)) stop("A setting in the export is not a number.")
  format(v, digits = 15)
}

build_r_script <- function(meta, source_name, engine_path = "R/engine.R") {
  engine <- readLines(engine_path, warn = FALSE)
  engine <- engine[!grepl("^# Required Notice|^# PolyForm Noncommercial", engine)]
  c("# An analysis exported from Nonconformity.",
    paste0("# Source: ", gsub("[\r\n]", " ", source_name)),
    paste0("# Exported: ", format(Sys.time(), "%Y-%m-%d %H:%M", tz = "UTC"), " UTC"),
    "#",
    "# This script reruns the detection on the clean series, the file the app",
    "# saves under Export as Clean series. Put that file beside this script and",
    "# name it series.csv, or change the path below. It needs base R only.",
    "#",
    "# The detection code from the app follows, unchanged, and the call that",
    "# reproduces this run comes after it.",
    "# Copyright Abhik Roy. PolyForm Noncommercial License 1.0.0.",
    "",
    engine,
    "",
    "series <- read.csv(\"series.csv\", stringsAsFactors = FALSE)",
    "series$stamp <- as.POSIXct(series$stamp, format = \"%Y-%m-%dT%H:%M:%SZ\", tz = \"UTC\")",
    "",
    paste0("result <- analyze_series(series, sens = ", rn(meta$sens), ", penalty = ", rn(meta$penalty),
           ", period_choice = ", rq(meta$period_choice), ", method = ", rq(meta$requested), ")"),
    "result <- list(series = result$series, events = event_agreement(result), meta = result$meta)",
    "",
    "# One row per event, in time order.",
    "print(result$events[, c(\"id\", \"type\", \"start\", \"end\", \"size\", \"rating\")])",
    "cat(\"Method:\", result$meta$method_label, \"\\n\")")
}

# The saved review ----

review_record <- function(source, fingerprint, columns, settings, known, decisions, model_notes) {
  list(
    app = APP_NAME, version = APP_VERSION,
    saved = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    source = source, fingerprint = fingerprint, columns = columns, settings = settings,
    known = if (is.null(known) || nrow(known) == 0) list() else lapply(seq_len(nrow(known)), function(i) list(
      start = format(known$start[i], "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      end = if (is.na(known$end[i])) NULL else format(known$end[i], "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      label = known$label[i])),
    decisions = decisions,
    model_notes = model_notes)
}

# Reading a saved review. The file came from outside the app, so nothing in
# it is trusted: each field is checked for its type and length, ids must look
# like the ids the app makes, statuses must be one of four words, and text
# is cut to a sane length. Anything that fails is dropped, not fatal.
read_review_file <- function(path) {
  if (file.size(path) > 5 * 1024^2) return(list(ok = FALSE, why = "That file is larger than any saved review would be."))
  raw <- tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE), error = function(e) NULL)
  if (!is.list(raw) || !identical(raw$app, APP_NAME)) {
    return(list(ok = FALSE, why = "That file is not a review saved by Nonconformity."))
  }
  text1 <- function(x, max = 500) {
    if (!is.character(x) || length(x) != 1 || is.na(x)) return(NA_character_)
    substr(gsub("[[:cntrl:]]", " ", x), 1, max)
  }
  num1 <- function(x, lo, hi, fallback) {
    v <- suppressWarnings(as.numeric(x))
    if (length(v) != 1 || !is.finite(v)) fallback else min(max(v, lo), hi)
  }
  st <- raw$settings %||% list()
  settings <- list(
    method = if (isTRUE(text1(st$method) %in% METHODS$key)) st$method else "resistant",
    sens = num1(st$sens, 2, 8, 4.5), penalty = num1(st$penalty, 2, 40, 10),
    cycle = if (isTRUE(text1(st$cycle) %in% CYCLE_CHOICES)) st$cycle else "auto")
  src <- raw$source %||% list()
  source <- list(kind = if (identical(text1(src$kind), "sample")) "sample" else "file",
                 sample = if (isTRUE(text1(src$sample) %in% names(SAMPLES))) src$sample else NA_character_,
                 name = text1(src$name, 300))
  cols <- raw$columns %||% list()
  columns <- list(time = text1(cols$time, 300), value = text1(cols$value, 300),
                  split = text1(cols$split, 300), split_value = text1(cols$split_value, 300),
                  duplicates = if (isTRUE(text1(cols$duplicates) %in% DUPLICATE_RULES)) cols$duplicates else "first")
  known <- empty_known()
  for (k in utils::head(raw$known %||% list(), 2000)) {
    if (!is.list(k)) next
    s <- suppressWarnings(as.POSIXct(text1(k$start, 40), format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
    e <- if (is.null(k$end)) as.POSIXct(NA) else suppressWarnings(as.POSIXct(text1(k$end, 40), format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
    lab <- text1(k$label, 200)
    if (is.na(s) || is.na(lab) || !nzchar(trimws(lab))) next
    known <- rbind(known, data.frame(start = s, end = e, label = lab, stringsAsFactors = FALSE))
  }
  id_ok <- function(id) grepl("^ev-(spike|dip|run|shift)-m?[0-9]{1,13}$", id)
  decisions <- list()
  for (id in utils::head(names(raw$decisions %||% list()), 20000)) {
    d <- raw$decisions[[id]]
    if (!id_ok(id) || !is.list(d) || !isTRUE(text1(d$status) %in% names(STATUS_WORDS))) next
    decisions[[id]] <- list(status = d$status, note = text1(d$note %||% "", 4000) %||% "")
  }
  notes <- list()
  for (id in utils::head(names(raw$model_notes %||% list()), 20000)) {
    n <- raw$model_notes[[id]]
    if (!id_ok(id) || !is.list(n) || is.na(text1(n$text, 4000))) next
    notes[[id]] <- list(model = text1(n$model %||% "", 128), text = text1(n$text, 4000))
  }
  list(ok = TRUE, source = source, fingerprint = text1(raw$fingerprint, 200), columns = columns,
       settings = settings, known = known, decisions = decisions, model_notes = notes)
}

empty_known <- function() {
  data.frame(start = as.POSIXct(character(0), tz = "UTC"), end = as.POSIXct(character(0), tz = "UTC"),
             label = character(0), stringsAsFactors = FALSE)
}

# Known events from a file: the first time column is the start, a column
# named end, finish, or until is the end, and a column named label, name,
# event, note, or description, or failing that the first text column, is
# the label.
read_known_file <- function(path, name) {
  rt <- read_table_file(path, name)
  if (!isTRUE(rt$ok)) {
    # A short list of known events is fine; only the ten row floor for a
    # series is lifted here.
    if (!grepl("fewer than ten rows", rt$why %||% "")) return(rt)
    ext <- tolower(tools::file_ext(name))
    df <- tryCatch(if (ext %in% c("tsv", "txt")) utils::read.delim(path, check.names = FALSE, stringsAsFactors = FALSE)
                   else utils::read.csv(path, check.names = FALSE, stringsAsFactors = FALSE),
                   error = function(e) NULL)
    if (is.null(df) || nrow(df) == 0) return(list(ok = FALSE, why = "The file could not be read."))
    rt <- list(ok = TRUE, df = df)
  }
  df <- rt$df
  nm <- tolower(names(df))
  times <- names(df)[vapply(df, function(x) { p <- parse_times(x); mean(!is.na(p$t)) >= 0.8 }, logical(1))]
  if (!length(times)) return(list(ok = FALSE, why = "No column of dates or times was found."))
  end_col <- names(df)[nm %in% c("end", "finish", "until", "stop", "end_time")]
  start_col <- setdiff(times, end_col)[1]
  label_col <- names(df)[nm %in% c("label", "name", "event", "note", "description", "title")][1]
  if (is.na(label_col)) label_col <- names(df)[vapply(df, is.character, logical(1)) & !names(df) %in% times][1]
  if (is.na(start_col) || is.na(label_col)) return(list(ok = FALSE, why = "A time column and a label column are both needed."))
  start <- parse_times(df[[start_col]])$t
  end <- if (length(end_col)) parse_times(df[[end_col[1]]])$t else as.POSIXct(rep(NA_real_, nrow(df)), origin = "1970-01-01", tz = "UTC")
  lab <- substr(gsub("[[:cntrl:]]", " ", as.character(df[[label_col]])), 1, 200)
  keep <- !is.na(start) & !is.na(lab) & nzchar(trimws(lab))
  if (!any(keep)) return(list(ok = FALSE, why = "No row had both a readable time and a label."))
  end[keep & !is.na(end) & end < start] <- NA
  list(ok = TRUE, known = data.frame(start = start[keep], end = end[keep], label = trimws(lab[keep]),
                                     stringsAsFactors = FALSE)[seq_len(min(sum(keep), 2000)), ],
       dropped = sum(!keep))
}

# The report ----
# One self contained page: inline styles, an inline SVG chart, and no
# request to any other server, so it opens anywhere, prints cleanly, and can
# be attached to a ticket as it is. Every piece of text passes through
# htmlEscape, since notes, labels, and file names are typed by people.

report_chart_svg <- function(res, ev, known, colors) {
  s <- res$series; n <- nrow(s)
  W <- 900; H <- 300; L <- 64; R <- 16; Tp <- 16; B <- 34
  # Long series are thinned for the picture, keeping the lowest and highest
  # reading in every slice so no spike disappears from the drawing.
  buckets <- 900
  idx <- if (n <= buckets * 2) seq_len(n) else {
    cut_at <- ceiling(seq_len(n) / (n / buckets))
    sort(unique(unlist(lapply(split(seq_len(n), cut_at), function(i) i[c(which.min(s$value[i]), which.max(s$value[i]))]))))
  }
  t0 <- as.numeric(s$stamp[1]); t1 <- as.numeric(s$stamp[n])
  yr <- range(c(s$value, s$lo, s$hi), finite = TRUE); pad <- diff(yr) * 0.06 + 1e-9; yr <- yr + c(-pad, pad)
  X <- function(t) L + (as.numeric(t) - t0) / max(1, t1 - t0) * (W - L - R)
  Y <- function(v) Tp + (yr[2] - v) / diff(yr) * (H - Tp - B)
  f <- function(x) sprintf("%.1f", x)
  band <- paste0("M", paste(f(X(s$stamp[idx])), f(Y(s$hi[idx])), collapse = " L"), " L",
                 paste(f(rev(X(s$stamp[idx]))), f(rev(Y(s$lo[idx]))), collapse = " L"), " Z")
  # The line breaks wherever readings are missing, as it does in the app.
  brk <- s$gap_before[idx]
  line <- paste(ifelse(brk | seq_along(idx) == 1, "M", "L"), f(X(s$stamp[idx])), f(Y(s$value[idx])), collapse = " ")
  ticks <- pretty(yr, 5); ticks <- ticks[ticks >= yr[1] & ticks <= yr[2]]
  grid <- paste(vapply(ticks, function(v) sprintf(
    '<line x1="%d" x2="%d" y1="%s" y2="%s" stroke="%s" stroke-width="1"/><text x="%d" y="%s" text-anchor="end" font-size="11" fill="%s">%s</text>',
    L, W - R, f(Y(v)), f(Y(v)), colors$br, L - 8, f(Y(v) + 4), colors$m, htmltools::htmlEscape(fmt_num(v))), ""), collapse = "")
  xt <- seq(t0, t1, length.out = 6)
  xlab <- paste(vapply(xt, function(t) sprintf('<text x="%s" y="%d" text-anchor="middle" font-size="11" fill="%s">%s</text>',
    f(X(t)), H - 10, colors$m, htmltools::htmlEscape(format(as.POSIXct(t, origin = "1970-01-01", tz = "UTC"),
      if (t1 - t0 > 400 * 86400) "%b %Y" else if (t1 - t0 > 3 * 86400) "%b %d" else "%H:%M", tz = "UTC"))), ""), collapse = "")
  kn <- if (!is.null(known) && nrow(known)) paste(vapply(seq_len(nrow(known)), function(i) {
    x <- X(known$start[i]); if (x < L || x > W - R) return("")
    sprintf('<line x1="%s" x2="%s" y1="%d" y2="%d" stroke="%s" stroke-dasharray="2 4"/><path d="M%s %d h9 l-3 4 l3 4 h-9 z" fill="%s"/>',
            f(x), f(x), Tp, H - B, colors$m, f(x), Tp, colors$m)
  }, ""), collapse = "") else ""
  marks <- if (nrow(ev)) paste(vapply(seq_len(nrow(ev)), function(i) {
    e <- ev[i, ]; x <- X(s$stamp[e$peak])
    y <- if (e$type == "shift") Tp + 14 else Y(s$value[e$peak])
    rule <- if (e$type == "shift") sprintf('<line x1="%s" x2="%s" y1="%d" y2="%d" stroke="%s" stroke-width="1.6" stroke-dasharray="4 4"/>',
                                           f(x), f(x), Tp, H - B, colors[[e$type]]) else ""
    paste0(rule, sprintf('<path transform="translate(%s %s)" d="%s" fill="%s" stroke="%s" stroke-width="1.2"/><text x="%s" y="%s" font-size="10" text-anchor="middle" fill="%s">%d</text>',
                         f(x - 8), f(y - 8), MARKER_PATHS[[e$type]], colors[[e$type]], colors$sf, f(x), f(y - 12), colors$t, i))
  }, ""), collapse = "") else ""
  sprintf(paste0('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="100%%" role="img" aria-label="The series with its expected range and numbered events">',
                 '<rect width="%d" height="%d" fill="%s"/>%s<path d="%s" fill="%s" fill-opacity="0.16"/>',
                 '<path d="%s" fill="none" stroke="%s" stroke-width="1.4" stroke-linejoin="round"/>%s%s%s</svg>'),
          W, H, W, H, colors$sf, grid, band, colors$accent, line, colors$line, kn, marks, xlab)
}

build_report <- function(res, ev, decisions, model_notes, known, source_name, check_lines,
                         chance_line, summary_line, model_summary = NULL) {
  e <- htmltools::htmlEscape
  colors <- palette_tokens("light", "standard")
  m <- res$meta
  counts <- table(factor(vapply(ev$id, function(i) decision_of(decisions, i)$status, ""),
                         levels = names(STATUS_WORDS)))
  ev_rows <- if (nrow(ev)) paste(vapply(seq_len(nrow(ev)), function(i) {
    x <- ev[i, ]; d <- decision_of(decisions, x$id); mn <- model_notes[[x$id]]
    paste0('<section class="ev"><h3><span class="num">', i, '</span>',
           marker_svg(x$type, colors[[x$type]], 14), " ", e(event_title(x$type, x$direction)),
           '</h3><p class="meta">', e(fmt_stamp(res$series$stamp[x$peak], m$cadence)), " &middot; ",
           e(fmt_mult(x$size)), " times the usual variation &middot; agreement ", e(tolower(RATING_WORDS[[x$rating]])),
           if (nzchar(x$known)) paste0(" &middot; matches ", e(x$known)) else "",
           '</p><p>', e(event_prose(x, res$series, m)), '</p><p class="agree">', e(agreement_prose(x, m)), '</p>',
           '<p class="decision"><strong>', e(STATUS_WORDS[[d$status]]), '</strong>',
           if (nzchar(d$note %||% "")) paste0(". ", e(d$note)) else "", '</p>',
           if (!is.null(mn)) paste0('<p class="model"><span>Model note from ', e(mn$model), '</span>', e(mn$text), '</p>') else "",
           '</section>')
  }, ""), collapse = "\n") else "<p>No events at these settings.</p>"
  known_rows <- if (!is.null(known) && nrow(known)) paste0("<ul>", paste(vapply(seq_len(nrow(known)), function(i)
    paste0("<li>", e(fmt_stamp(known$start[i], m$cadence)),
           if (!is.na(known$end[i])) paste0(" to ", e(fmt_stamp(known$end[i], m$cadence))) else "",
           ": ", e(known$label[i]), "</li>"), ""), collapse = ""), "</ul>") else "<p>None recorded.</p>"
  paste0('<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">',
    '<title>', e(paste("Review of", source_name)), '</title><style>',
    'body{font-family:-apple-system,"Segoe UI",Inter,system-ui,sans-serif;color:#151b23;max-width:920px;margin:32px auto;padding:0 24px;line-height:1.55;font-size:15px}',
    'h1{font-family:Georgia,serif;font-size:30px;margin:0 0 4px}h2{font-size:18px;margin:30px 0 8px;border-bottom:1px solid #d5dbe2;padding-bottom:4px}',
    'h3{font-size:16px;margin:0 0 4px;display:flex;align-items:center;gap:8px}.num{font-family:monospace;color:#4c5866}',
    '.sub,.meta{color:#4c5866;font-size:13.5px}.ev{padding:14px 0;border-bottom:1px solid #eef1f4;break-inside:avoid}',
    '.agree{color:#4c5866}.decision{background:#eef1f4;padding:8px 12px;border-radius:8px}',
    '.model{border:1px dashed #d5dbe2;padding:8px 12px;border-radius:8px}.model span{display:block;color:#4c5866;font-size:12px}',
    'table{border-collapse:collapse;font-size:14px}td{padding:4px 14px 4px 0;vertical-align:top}td:first-child{color:#4c5866}',
    '@media print{body{margin:0}h2{break-after:avoid}}</style></head><body>',
    '<h1>Review of ', e(source_name), '</h1>',
    '<p class="sub">Prepared with ', e(APP_NAME), ' ', e(APP_VERSION), ' on ', e(format(Sys.time(), "%B %d, %Y", tz = "UTC")), '</p>',
    '<p>', e(summary_line), '</p>',
    '<p>', sprintf("%d confirmed, %d expected, %d dismissed, and %d not yet reviewed.",
                   counts[["confirmed"]], counts[["expected"]], counts[["dismissed"]], counts[["new"]]), '</p>',
    report_chart_svg(res, ev, known, colors),
    if (!is.null(model_summary)) paste0('<h2>Model summary</h2><p class="model"><span>Written by ', e(model_summary$model),
                                        ' from the analysis and the decisions above. Not a computed result.</span>', e(model_summary$text), '</p>') else "",
    '<h2>Events</h2>', ev_rows,
    '<h2>Known events</h2>', known_rows,
    '<h2>How the events were found</h2><table>',
    '<tr><td>Method</td><td>', e(m$method_label), '</td></tr>',
    '<tr><td>Sensitivity</td><td>', e(sprintf("%.2f times the usual variation", m$sens)), '</td></tr>',
    if (m$method == "resistant") paste0('<tr><td>Shift caution</td><td>', e(rn(m$penalty)), '</td></tr>') else "",
    '<tr><td>Rhythm removed</td><td>', e(if (length(m$cycles)) listing(CYCLE_NAMES[m$cycles]) else "None"), '</td></tr>',
    '<tr><td>Usual variation</td><td>', e(fmt_num(m$scale)), '</td></tr>',
    '<tr><td>Chance check</td><td>', e(chance_line %||% "Not run."), '</td></tr></table>',
    '<h2>Data check</h2><ul>', paste0("<li>", e(check_lines), "</li>", collapse = ""), '</ul>',
    '<p class="sub">', e(APP_NAME), ' is released under the PolyForm Noncommercial License 1.0.0. Copyright 2026 Abhik Roy.</p>',
    '</body></html>')
}
