# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# start.R
# The screen the app opens on. It asks one thing of a new reader, which way
# in, and lets everything else wait until it is needed.

start_icon <- function(which) {
  path <- switch(which,
    sample = '<path d="M3 17l5-6 4 3 5-8 4 5" /><circle cx="17" cy="6" r="1.6" />',
    file = '<path d="M6 3h8l4 4v14H6z" /><path d="M14 3v4h4M9 13h6M9 17h6" />',
    resume = '<path d="M5 4h14v16l-7-4-7 4z" /><path d="M9 9l2 2 4-4" />')
  HTML(sprintf('<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">%s</svg>', path))
}

# A small line drawing of each sample, so the choice is made by shape as
# much as by name. The series is thinned to a hundred points or so.
sparkline <- function(value, w = 220, h = 44) {
  idx <- unique(round(seq(1, length(value), length.out = min(length(value), 110))))
  v <- value[idx]
  rng <- range(v); if (diff(rng) == 0) rng <- rng + c(-1, 1)
  x <- (seq_along(v) - 1) / (length(v) - 1) * (w - 4) + 2
  y <- h - 3 - (v - rng[1]) / diff(rng) * (h - 6)
  HTML(sprintf('<svg viewBox="0 0 %d %d" preserveAspectRatio="none" aria-hidden="true"><polyline class="spark" points="%s"/></svg>',
               w, h, paste(sprintf("%.1f,%.1f", x, y), collapse = " ")))
}

# The picture beside the headline: a series inside its expected band, with
# one reading breaking out and a ring that pulses around it. With reduced
# motion asked for, the ring stays still.
start_art <- function() {
  set.seed(3)
  n <- 72
  base <- 92 + 22 * sin((1:n) / n * 4 * pi)
  y <- base + stats::rnorm(n, 0, 3)
  y[50] <- base[50] - 46
  x <- 20 + (0:(n - 1)) * (420 / (n - 1))
  pts <- paste(sprintf("%.1f,%.1f", x, y), collapse = " ")
  upper <- paste(sprintf("%.1f,%.1f", x, base - 14), collapse = " ")
  lower <- paste(sprintf("%.1f,%.1f", rev(x), rev(base + 14)), collapse = " ")
  HTML(paste0(
    '<svg viewBox="0 0 460 200" role="img" aria-label="A series inside its expected range, with one reading far above it">',
    '<polygon class="art-band" points="', upper, " ", lower, '"/>',
    '<polyline class="art-line" points="', pts, '"/>',
    sprintf('<circle class="art-ping" cx="%.1f" cy="%.1f" r="12"/>', x[50], y[50]),
    sprintf('<path class="art-mark" d="M%.1f %.1f l9 16 h-18 z" fill="var(--spike)"/>', x[50], y[50] - 10),
    '<text class="art-caption" x="20" y="190">usual range</text>',
    sprintf('<text class="art-caption" x="%.1f" y="%.1f" text-anchor="middle">this one</text>', x[50], y[50] - 18),
    '</svg>'))
}

start_view <- function() {
  div(class = "start",
    div(class = "start-hero",
      div(
        div(class = "start-eyebrow", "Anomaly review for time series"),
        h1(class = "start-title", "What changed, and when?"),
        tags$p(class = "start-lede",
          "Nonconformity learns the usual rhythm of your data, points to every moment that breaks it, and walks you through each one until the review is done.")),
      div(class = "start-art", start_art())),

    div(class = "ways",
      tags$button(type = "button", class = "way", id = "way-sample", `aria-expanded` = "false",
        `aria-controls` = "start-samples", onclick = "Nonconformity.toggleSamples()",
        span(class = "way-icon", start_icon("sample")),
        span(class = "way-title", "Try a sample"),
        span(class = "way-text", "Four realistic series with events planted at known moments. See a full review in a minute."),
        span(class = "way-go", "Choose a sample")),
      # The file control is part of the static page and covers the whole card,
      # so a press anywhere on the card opens the file chooser.
      tags$label(class = "way", id = "way-file",
        span(class = "way-icon", start_icon("file")),
        span(class = "way-title", "Open my data"),
        span(class = "way-text", "CSV, Excel, SPSS, or Stata. The app finds the time and value columns and you confirm."),
        span(class = "way-go", "Choose a file"),
        tags$input(id = "file", type = "file", accept = paste(file_accept(), collapse = ","),
                   `aria-label` = "Choose a data file")),
      tags$label(class = "way", id = "way-resume",
        span(class = "way-icon", start_icon("resume")),
        span(class = "way-title", "Continue a review"),
        span(class = "way-text", "Open a review you saved, with its decisions, notes, and known events, and pick up where you stopped."),
        span(class = "way-go", "Open a saved review"),
        tags$input(id = "review_file", type = "file", accept = ".json,application/json",
                   `aria-label` = "Choose a saved review"))),

    div(id = "start-samples", class = "start-samples", role = "region", `aria-label` = "Samples",
      div(class = "section-label", "Samples"),
      div(class = "sample-grid",
        lapply(names(SAMPLES), function(key) {
          s <- SAMPLES[[key]]
          tags$button(type = "button", class = "sample-pick", `data-sample` = key,
            span(class = "sp-name", s$title),
            sparkline(s$make()$value),
            span(class = "sp-sub", s$sub))
        }))),

    div(class = "section-label", "How a review goes"),
    div(class = "steps-strip",
      div(class = "step-item", span(class = "step-num", "1"),
        div(h3("Load a series"), tags$p("Times in one column, readings in another. Gaps, odd dates, and repeated times are handled and reported."))),
      div(class = "step-item", span(class = "step-num", "2"),
        div(h3("Review each event"), tags$p("Read what happened, see whether the checks agree, then confirm, expect, or dismiss it, with a note."))),
      div(class = "step-item", span(class = "step-num", "3"),
        div(h3("Take the report"), tags$p("A printable report, the events as a spreadsheet, an R script that reruns it all, and a review you can reopen.")))),
    tags$p(class = "start-foot",
      "Everything runs on this computer. Nothing is uploaded, and every number comes from readable R code."))
}
