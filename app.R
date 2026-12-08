# Nonconformity: find where your data breaks its own pattern.
# Required Notice: Copyright Abhik Roy
# Licensed under the PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# app.R
# A review tool for series of timestamped readings. The detection is
# classical and transparent, lives in R/engine.R, and runs without this
# file. What lives here is the wiring: the page, the review it hosts, the
# exports, and the optional local model, which may suggest and summarize but
# never touches a number.
#
# Every script and the stylesheet are embedded into the page rather than
# linked as separate files, because a linked file can fail to load in some
# run environments and leave the whole interface inert. If the page renders,
# the behavior is there.

library(shiny)
suppressPackageStartupMessages(library(jsonlite))

for (f in c("info", "engine", "samples", "formats", "prose", "appearance", "runtime",
            "models", "setup", "show_me", "help", "start", "export")) {
  source(file.path("R", paste0(f, ".R")))
}

# Shiny refuses an upload over this size before it reaches R.
options(shiny.maxRequestSize = MAX_UPLOAD_MB * 1024^2)

read_text <- function(path) paste(readLines(path, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
brand_icon <- read_text("icons/nonconformity-icon-mono.svg")

# The page

header_bar <- tags$header(class = "app-header",
  tags$a(class = "brand", href = "#", onclick = "Nonconformity.showView('start'); return false;",
    `aria-label` = paste(APP_NAME, "home"),
    span(class = "brand-icon", HTML(brand_icon)),
    span(class = "brand-text", span(class = "brand-mark", APP_NAME), span(class = "brand-tag", APP_TAG))),
  div(class = "view-switch", role = "tablist", `aria-label` = "Views",
    tags$button(type = "button", class = "view-btn", role = "tab", `data-view-tab` = "start",
                `aria-selected` = "true", "Start"),
    tags$button(type = "button", class = "view-btn", role = "tab", `data-view-tab` = "review",
                `aria-selected` = "false", "Review")),
  div(class = "header-spacer"),
  # One thing the app can set up for you, then two places to look things up.
  tags$nav(class = "header-links", `aria-label` = "App",
    actionLink("open_models", "Local model", class = "header-link"),
    span(class = "nav-gap", `aria-hidden` = "true"),
    actionLink("open_help", "Help", class = "header-link"),
    actionLink("open_settings", "Settings", class = "header-link")))

# One line in the Export menu: a download link with what it gives and a
# short note on what it is for, so the choice is made without opening Help.
menu_item <- function(id, title, sub) {
  downloadLink(id, span(span(title), span(class = "mi-sub", sub)))
}

# The Detection panel. Its controls are static parts of the page rather than
# rendered outputs, so changing one never rebuilds the others or loses the
# position of a slider in mid drag. Shift caution shows only for the method
# that reads it, so no control on screen ever does nothing.
detect_panel <- div(id = "detect-panel", class = "detect-panel", role = "region", `aria-label` = "Detection settings",
  div(
    div(class = "detect-label", "Method"),
    tags$p(class = "detect-note", "How the usual level is learned. Each method is described in Help."),
    div(class = "method-choice",
      radioButtons("method", NULL, selected = "resistant",
        choiceNames = lapply(seq_len(nrow(METHODS)), function(i)
          span(tags$strong(METHODS$label[i]), tags$br(), span(class = "hint", METHODS$blurb[i]))),
        choiceValues = METHODS$key))),
  div(
    div(class = "detect-label", "Sensitivity"),
    tags$p(class = "detect-note", "How far from the usual level a reading must sit to count, in multiples of the usual variation. Lower finds more."),
    sliderInput("sens", NULL, min = 2, max = 8, value = 4.5, step = 0.25, width = "100%"),
    conditionalPanel("input.method == 'resistant'",
      div(class = "detect-label", "Shift caution"),
      tags$p(class = "detect-note", "How much proof a lasting change of level needs. Higher asks for more."),
      sliderInput("penalty", NULL, min = 2, max = 40, value = 10, step = 1, width = "100%")),
    div(class = "detect-label", "Rhythm to remove"),
    selectInput("cycle", NULL, choices = CYCLE_CHOICES, selected = "auto", width = "100%", selectize = FALSE)),
  div(class = "detect-side", uiOutput("detect_side")))

# The Review view. Before any data it shows a short note pointing back to
# Start; afterward the bar, the queue, the chart, the event in focus, and
# the known events. The queue, focus card, and progress are filled by
# www/review.js from one message per analysis, so moving through events and
# deciding about them never waits on the server.
review_view <- div(class = "review",
  div(class = "review-empty",
    h2("Nothing to review yet"),
    tags$p("Open a sample or a file of your own from the Start screen, and the review will be waiting here."),
    tags$button(type = "button", class = "btn btn-primary", `data-view-tab` = "start", "Go to Start")),
  div(class = "review-main",
    div(class = "review-bar",
      div(class = "source", uiOutput("source_line")),
      div(class = "bar-actions",
        actionButton("open_data", "Data", class = "btn"),
        tags$button(id = "toggle-detect", type = "button", class = "btn", `aria-expanded` = "false",
                    `aria-controls` = "detect-panel", "Detection"),
        div(class = "menu", id = "export-menu",
          tags$button(type = "button", class = "btn btn-primary", `aria-haspopup` = "true",
                      `aria-expanded` = "false", "Export"),
          div(class = "menu-list", role = "menu",
            menu_item("dl_report", "Report", "A page to read, print, or attach"),
            menu_item("dl_events", "Events", "One row per event, as a CSV"),
            div(class = "menu-sep"),
            menu_item("dl_series", "Clean series", "The readings as analyzed, as a CSV"),
            menu_item("dl_script", "R script", "Reruns the analysis in plain R"),
            div(class = "menu-sep"),
            menu_item("dl_review", "Saved review", "Decisions and notes, to open later"))))),
    detect_panel,
    # The overview: what was found, in a sentence and a few tiles, before any
    # single event. It is drawn by www/review.js from the same message as the
    # queue, so it always agrees with it.
    tags$section(id = "overview", class = "overview", `aria-label` = "What was found"),
    div(id = "review-done", class = "done-banner", role = "status",
      tags$strong("Every event has a decision."),
      span("The report is ready to take."),
      span(class = "spacer"),
      downloadButton("dl_report_done", "Download the report", class = "btn btn-primary")),
    div(class = "review-grid",
      # The left column holds the lists: the queue of events and the known
      # events. The right column holds the picture and the event in focus.
      div(class = "review-side",
        div(class = "pane queue", id = "queue",
          div(class = "pane-title", span("Events")),
          div(class = "queue-controls",
            tags$label("Show",
              tags$select(id = "q-filter", `aria-label` = "Which events to show",
                tags$option(value = "all", "All"), tags$option(value = "todo", "To review"),
                tags$option(value = "confirmed", "Confirmed"), tags$option(value = "expected", "Expected"),
                tags$option(value = "dismissed", "Dismissed"))),
            tags$label("Order",
              tags$select(id = "q-sort", `aria-label` = "Order the events",
                tags$option(value = "weight", "Largest first"), tags$option(value = "time", "In time order")))),
          tags$ul(id = "queue-list", class = "queue-list", `aria-label` = "Events"),
          div(class = "queue-keys", tags$kbd("J"), " ", tags$kbd("K"), " move, ", tags$kbd("C"), " ", tags$kbd("E"), " ",
              tags$kbd("D"), " decide, ", tags$kbd("N"), " note")),
        div(class = "pane", id = "known-card",
          div(class = "pane-title", span("Known events")),
          tags$ul(id = "known-list", class = "known-list"),
          div(class = "known-actions",
            actionButton("add_known", "Add one", class = "btn"),
            tags$label(class = "btn file-btn", "Load a list",
              tags$input(id = "known_file", type = "file", accept = ".csv,.tsv,.txt,.xlsx,.xls",
                         `aria-label` = "Load known events from a file"))))),
      div(class = "review-main-col",
        # The chart toolbar keeps one choice in view, how much of the series
        # to show, and tucks the layers and the save formats into menus,
        # since they are set once and rarely touched again.
        div(class = "pane chart-card", id = "chart-card",
          div(class = "chart-toolbar",
            div(class = "seg-small", role = "group", `aria-label` = "How much of the series to show",
              tags$button(type = "button", `data-focus` = "all", `aria-pressed` = "true", "Whole series"),
              tags$button(type = "button", `data-focus` = "event", `aria-pressed` = "false", "Around this event"),
              tags$button(type = "button", `data-focus` = "tail", `aria-pressed` = "false", "Latest quarter")),
            div(class = "toolbar-right",
              div(class = "menu", id = "layers-menu",
                tags$button(type = "button", class = "btn icon-btn", `aria-haspopup` = "true", `aria-expanded` = "false", "Layers"),
                div(class = "menu-list", role = "group", `aria-label` = "Layers",
                  tags$label(class = "layer", tags$input(type = "checkbox", id = "show-band", checked = NA), "Expected range"),
                  tags$label(class = "layer", tags$input(type = "checkbox", id = "show-marks", checked = NA), "Events"),
                  tags$label(class = "layer", tags$input(type = "checkbox", id = "show-known", checked = NA), "Known events"),
                  tags$label(class = "layer", tags$input(type = "checkbox", id = "show-trend"), "Trend"))),
              div(class = "menu", id = "save-menu",
                tags$button(type = "button", class = "btn icon-btn", `aria-haspopup` = "true", `aria-expanded` = "false", "Save chart"),
                div(class = "menu-list", role = "menu",
                  tags$button(type = "button", `data-chart-export` = "svg", span("SVG"), span(class = "mi-sub", "For editing and print")),
                  tags$button(type = "button", `data-chart-export` = "png", span("PNG"), span(class = "mi-sub", "For slides and documents")))))),
          div(id = "chart-wrap", class = "chart-wrap",
            div(id = "chart-host"),
            div(id = "chart-tip", class = "chart-tip", `aria-hidden` = "true"),
            div(id = "chart-live", class = "sr-live", `aria-live` = "polite")),
          div(class = "chart-legend", `aria-hidden` = "true",
            lapply(names(MARKER_PATHS), function(t) span(HTML(marker_svg(t, size = 13)), tools::toTitleCase(EVENT_WORDS[[t]]))))),
        div(class = "pane", id = "focus-card", `aria-live` = "polite", div(id = "focus-body")),
        uiOutput("model_card")))))

# Bootstrap 5 through bslib, the same base as the other apps in the portfolio,
# with every color it brings replaced by the tokens in www/app.css. The
# small style line after the stylesheet swaps the empty Review note for the
# review once data has arrived.
ui <- fluidPage(
  theme = bslib::bs_theme(version = 5),
  title = APP_NAME,
  lang = "en",
  tags$head(
    tags$meta(name = "viewport", content = "width=device-width, initial-scale=1"),
    tags$meta(name = "color-scheme", content = "dark light"),
    # No favicon is requested; the mark does not survive at that size.
    tags$link(rel = "icon", href = "data:,"),
    tags$style(HTML(read_text("www/app.css"))),
    tags$style(HTML("body:not(.has-data) .review-main{display:none}body.has-data .review-empty{display:none}")),
    show_me_script(),
    tags$script(HTML(read_text("www/ui.js"))),
    tags$script(HTML(read_text("www/chart.js"))),
    tags$script(HTML(read_text("www/review.js"))),
    tags$script(HTML(read_text("www/tour.js"))),
    tags$script(HTML(read_text("www/guide.js")))),
  header_bar,
  tags$main(id = "main",
    div(class = "view is-on", `data-view` = "start", start_view()),
    div(class = "view", `data-view` = "review", review_view)),
  tags$footer(class = "app-foot",
    paste0(APP_NAME, " ", APP_VERSION, ". Copyright 2026 Abhik Roy, released under the PolyForm Noncommercial License 1.0.0.")))

# The server

server <- function(input, output, session) {

  prefs <- read_prefs()
  pref_url <- reactiveVal(prefs$ollama_url)
  pref_model <- reactiveVal(prefs$ollama_model)

  # One place holds everything the session knows about the review.
  rv <- reactiveValues(table = NULL, file_name = NULL, guess = NULL, df = NULL,
                       source = NULL, columns = NULL, check = NULL, known = empty_known(),
                       decisions = list(), model_notes = list(), pending = NULL,
                       model_summary = NULL, chat = list(), focus = NULL)

  # Settings arrive over the socket, which can carry values no control could
  # produce, so each is held to its range or its list before use.
  clamp <- function(x, lo, hi, fallback) {
    x <- suppressWarnings(as.numeric(x))
    if (length(x) != 1 || !is.finite(x)) fallback else min(max(x, lo), hi)
  }
  settings <- reactive(list(
    method = if (isTRUE(input$method %in% METHODS$key)) input$method else "resistant",
    sens = clamp(input$sens, 2, 8, 4.5),
    penalty = clamp(input$penalty, 2, 40, 10),
    cycle = if (isTRUE(input$cycle %in% CYCLE_CHOICES)) input$cycle else "auto"))

  file_base <- reactive({
    nm <- rv$source$name %||% "nonconformity"
    base <- tolower(gsub("[^A-Za-z0-9]+", "-", tools::file_path_sans_ext(nm)))
    base <- substr(gsub("^-+|-+$", "", base), 1, 40)
    if (!nzchar(base)) "nonconformity" else base
  })

  # Starting a series replaces the review. Decisions and notes belong to one
  # series, so they are cleared, unless the same file is being opened again
  # with different columns or rules, when they are kept.
  start_series <- function(df, source, columns = NULL, check = NULL, known = NULL, keep = FALSE) {
    rv$df <- df; rv$source <- source; rv$columns <- columns; rv$check <- check
    if (!keep) {
      rv$decisions <- list(); rv$model_notes <- list(); rv$model_summary <- NULL; rv$chat <- list()
      rv$known <- if (is.null(known)) empty_known() else known
    }
    session$sendCustomMessage("show-view", "review")
  }

  # Samples ----
  observeEvent(input$sample, {
    key <- input$sample
    if (!is.character(key) || length(key) != 1 || !key %in% names(SAMPLES)) return(NULL)
    s <- SAMPLES[[key]]
    rv$table <- NULL
    start_series(s$make(), list(kind = "sample", sample = key, name = s$title), known = s$known)
  })

  # A file of one's own ----
  observeEvent(input$file, {
    f <- input$file
    rt <- read_table_file(f$datapath, f$name)
    if (!isTRUE(rt$ok)) {
      showModal(modalDialog(title = "That file could not be used", rt$why, easyClose = TRUE,
                            footer = modalButton("Close")))
      return(NULL)
    }
    rv$table <- rt$df; rv$file_name <- f$name; rv$guess <- guess_columns(rt$df)
    show_data_modal()
  })

  # The data dialog. The app guesses which columns hold the times and the
  # readings, and the reader confirms, because a wrong guess silently
  # analyzed would be worse than one more click. The preview below the
  # choices shows exactly what will be read before anything is analyzed.
  show_data_modal <- function() {
    tb <- rv$table
    if (is.null(tb)) {
      # A sample has no columns to choose, so only the data check is shown.
      res <- base_result()
      showModal(modalDialog(title = NULL, size = "l", easyClose = TRUE, footer = modalButton("Close"),
        h2("Data check"),
        tags$ul(class = "check-list", lapply(if (is.null(res)) "Nothing is loaded." else data_check_lines(rv$check, res$meta), tags$li))))
      return(invisible(NULL))
    }
    g <- rv$guess; cols <- rv$columns
    pick <- function(saved, guessed) if (!is.null(saved) && !is.na(saved) && saved %in% names(tb)) saved else guessed
    showModal(modalDialog(title = NULL, size = "l", easyClose = FALSE,
      footer = tagList(modalButton("Cancel"), actionButton("use_columns", "Start the review", class = "btn btn-primary")),
      h2("Set up your data"),
      tags$p(class = "modal-lede", sprintf("%s has %s rows and %s columns. Check the choices below, then start.",
        rv$file_name, format(nrow(tb), big.mark = ","), ncol(tb))),
      div(class = "data-grid",
        selectInput("col_time", "Times are in", choices = names(tb),
                    selected = pick(cols$time, if (is.na(g$time_pick)) names(tb)[1] else g$time_pick), selectize = FALSE, width = "100%"),
        selectInput("col_value", "Readings are in", choices = names(tb),
                    selected = pick(cols$value, if (is.na(g$value_pick)) names(tb)[min(2, ncol(tb))] else g$value_pick), selectize = FALSE, width = "100%"),
        selectInput("col_split", "Several series? Split by", choices = c("No, one series" = "", names(tb)),
                    selected = pick(cols$split, if (length(g$split)) g$split[1] else ""), selectize = FALSE, width = "100%"),
        uiOutput("split_value_ui"),
        selectInput("dup_rule", "When readings share a time", choices = DUPLICATE_RULES,
                    selected = cols$duplicates %||% "first", selectize = FALSE, width = "100%")),
      uiOutput("data_preview")))
  }
  observeEvent(input$open_data, show_data_modal())

  output$split_value_ui <- renderUI({
    tb <- rv$table; col <- input$col_split
    if (is.null(tb) || is.null(col) || !nzchar(col) || !col %in% names(tb)) return(NULL)
    vals <- sort(unique(stats::na.omit(as.character(tb[[col]]))))
    vals <- utils::head(vals, 200)
    sel <- if (!is.null(rv$columns$split_value) && rv$columns$split_value %in% vals) rv$columns$split_value else vals[1]
    selectInput("col_split_value", "Which series", choices = vals, selected = sel, selectize = FALSE, width = "100%")
  })

  # What the chosen columns would produce, recomputed as the choices change.
  preview <- reactive({
    tb <- rv$table
    req(tb, input$col_time, input$col_value)
    split <- input$col_split %||% ""
    build_series(tb, input$col_time, input$col_value,
                 if (nzchar(split)) split else NA, input$col_split_value %||% NA, input$dup_rule %||% "first")
  })

  output$data_preview <- renderUI({
    p <- tryCatch(preview(), error = function(e) list(ok = FALSE, why = conditionMessage(e)))
    if (!isTRUE(p$ok)) return(div(class = "setup-note", role = "status", p$why))
    cad <- infer_cadence(p$df$stamp)
    head_rows <- utils::head(p$df, 5)
    tagList(
      h3("What the app will read"),
      tags$p(sprintf("%s, taken %s, from %s to %s.", plural(nrow(p$df), "reading"), cad$every,
                     fmt_stamp(min(p$df$stamp), cad), fmt_stamp(max(p$df$stamp), cad))),
      div(class = "data-preview", tags$table(
        tags$thead(tags$tr(tags$th("Time"), tags$th("Reading"))),
        tags$tbody(lapply(seq_len(nrow(head_rows)), function(i) tags$tr(
          tags$td(format(head_rows$stamp[i], "%Y-%m-%d %H:%M:%S", tz = "UTC")), tags$td(fmt_num(head_rows$value[i]))))))),
      tags$ul(class = "check-list", lapply(Filter(Negate(is.null), c(
        if (p$check$bad_time + p$check$bad_value > 0) sprintf("%s will be left out for a missing time or number.",
                                                               plural(p$check$bad_time + p$check$bad_value, "row")),
        if (p$check$shared > 0) sprintf("%s share a time with another row.", plural(p$check$shared, "reading")),
        if (isTRUE(p$check$ambiguous)) sprintf("Dates read either way. They were taken %s.",
                                               if (p$check$time_how == "month_first") "month first" else "day first"))), tags$li)))
  })

  # Starting the review from the dialog. A saved review waiting for its data
  # is applied once the data it was written about has loaded.
  observeEvent(input$use_columns, {
    p <- tryCatch(preview(), error = function(e) list(ok = FALSE, why = conditionMessage(e)))
    if (!isTRUE(p$ok)) { showNotification(p$why, type = "error"); return(NULL) }
    split <- input$col_split %||% ""
    columns <- list(time = input$col_time, value = input$col_value,
                    split = if (nzchar(split)) split else NA_character_,
                    split_value = if (nzchar(split)) input$col_split_value %||% NA_character_ else NA_character_,
                    duplicates = input$dup_rule %||% "first")
    removeModal()
    pending <- rv$pending
    same_file <- !is.null(rv$source) && identical(rv$source$name, rv$file_name)
    start_series(p$df, list(kind = "file", name = rv$file_name), columns, p$check, keep = same_file)
    if (!is.null(pending)) apply_pending(pending, p$df)
  })

  # Analysis ----
  # The analysis runs on the series and the settings. The known events are
  # matched afterward, so adding one does not run the detection again.
  base_result <- reactive({
    df <- rv$df
    if (is.null(df)) return(NULL)
    s <- settings()
    tryCatch({
      res <- analyze_series(df, s$sens, s$penalty, s$cycle, s$method)
      res$events <- event_agreement(res)
      res
    }, error = function(e) {
      showNotification(paste0("The analysis could not finish: ", conditionMessage(e),
                              ". Another method or rhythm setting may work."), type = "error", duration = NULL)
      NULL
    })
  })

  full_result <- reactive({
    res <- base_result()
    if (is.null(res)) return(NULL)
    res$events <- match_known(res$events, res$series, rv$known, res$meta$cadence$step)
    res
  })

  # The chance check reruns the method a few times, so it waits until the
  # settings stop moving before it starts.
  chance <- debounce(reactive({
    res <- base_result()
    if (is.null(res)) return(NULL)
    tryCatch(chance_check(res), error = function(e) NULL)
  }), 400)

  # The one sentence summary appears in several places and is built once.
  # The chance check reaches the overview on its own, so its few seconds of
  # rehearsal never hold up the queue or replay the chart.
  observe({
    res <- full_result(); ch <- chance()
    if (is.null(res)) return(NULL)
    session$sendCustomMessage("chance", list(
      text = chance_prose(ch, res$meta$n) %||% "",
      count = if (is.null(ch) || !is.finite(ch$mean)) NULL else round(ch$mean, 1)))
  })

  summary_line <- reactive({ res <- full_result(); if (is.null(res)) "" else overall_prose(res) })

  # Times travel to the page as milliseconds since 1970, the unit the
  # browser counts in, so no time zone is ever reinterpreted on the way.
  iso_ms <- function(t) as.numeric(t) * 1000

  # Everything the page needs for one analysis, in one message. The prose
  # is built here, in R, so the page shows exactly the sentences the report
  # will print. Decisions are read without taking a dependency on them, or
  # every decision would send the whole analysis back to the page.
  payload <- function(res) {
    s <- res$series; m <- res$meta; ev <- res$events
    events <- if (nrow(ev)) lapply(seq_len(nrow(ev)), function(i) {
      e <- ev[i, ]
      seen <- strsplit(e$seen_by, "|", fixed = TRUE)[[1]]
      ran <- METHODS$label[METHODS$label %in% unique(c(seen, METHODS$label))]
      list(id = e$id, type = e$type, direction = e$direction,
           title = event_title(e$type, e$direction),
           when = fmt_stamp(s$stamp[e$peak], m$cadence),
           when_full = if (e$len > 1 && e$type != "shift")
             paste(fmt_stamp(s$stamp[e$start], m$cadence), "to", fmt_stamp(s$stamp[e$end], m$cadence))
             else fmt_stamp(s$stamp[e$peak], m$cadence),
           start_t = iso_ms(s$stamp[e$start]), end_t = iso_ms(s$stamp[e$end]), peak_t = iso_ms(s$stamp[e$peak]),
           value = s$value[e$peak], expected = s$expected[e$peak],
           size = e$size, size_text = paste0(fmt_mult(e$size), "×"), len = e$len, weight = e$weight,
           levels_text = if (e$type == "shift") paste(fmt_num(e$before_level), "to", fmt_num(e$after_level)) else "",
           prose = event_prose(e, s, m), agree_text = agreement_prose(e, m), rating = e$rating,
           observed_text = fmt_num(s$value[e$peak]), expected_text = fmt_num(s$expected[e$peak]),
           before_text = fmt_num(e$before_level), after_text = fmt_num(e$after_level),
           seen_n = e$seen_n, seen_of = e$seen_of, margin_text = paste0(fmt_mult(e$margin), "\u00d7"),
           holds = if (is.na(e$holds)) NULL else isTRUE(e$holds),
           snippet = event_snippet(s, e),
           methods = lapply(METHODS$label, function(l) list(label = l, seen = l %in% seen)),
           known = e$known)
    }) else list()
    # Past twenty thousand readings the browser is sent the lowest and
    # highest reading in each of eight thousand slices, plus every reading
    # an event touches, which keeps the chart honest and the page quick.
    keep <- seq_len(nrow(s))
    if (nrow(s) > 20000) {
      slice <- ceiling(seq_len(nrow(s)) / (nrow(s) / 8000))
      keep <- unlist(lapply(split(seq_len(nrow(s)), slice), function(i) i[c(which.min(s$value[i]), which.max(s$value[i]))]))
      if (nrow(ev)) keep <- c(keep, unlist(lapply(seq_len(nrow(ev)), function(i) ev$start[i]:ev$end[i])))
      keep <- sort(unique(keep))
    }
    known <- rv$known
    list(
      series = data.frame(stamp = format(s$stamp[keep], "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
                          value = s$value[keep], lo = s$lo[keep], hi = s$hi[keep],
                          trend = s$trend[keep], gap = s$gap_before[keep]),
      events = events,
      known = if (nrow(known)) lapply(seq_len(nrow(known)), function(i) list(
        start_t = iso_ms(known$start[i]), end_t = if (is.na(known$end[i])) NULL else iso_ms(known$end[i]),
        label = known$label[i], when = fmt_stamp(known$start[i], m$cadence))) else list(),
      decisions = if (length(isolate(rv$decisions))) isolate(rv$decisions) else setNames(list(), character(0)),
      model_notes = if (length(isolate(rv$model_notes))) isolate(rv$model_notes) else setNames(list(), character(0)),
      model = list(ready = isolate(model_ready())),
      meta = list(file_base = isolate(file_base()), name = isolate(rv$source$name) %||% "",
                  summary = overall_prose(res), method = m$method_label))
  }

  # A new analysis goes to the page whenever the data, the settings, or the
  # known events change.
  observe({
    res <- full_result()
    if (is.null(res)) return(NULL)
    session$sendCustomMessage("review", payload(res))
  })

  # The review bar and the Detection panel sit inside parts of the page that
  # start hidden, and Shiny pauses hidden outputs, so these two always run.
  output$source_line <- renderUI({
    res <- full_result()
    if (is.null(res)) return(NULL)
    m <- res$meta
    tagList(div(class = "source-name", rv$source$name),
            div(class = "source-facts", sprintf("%s · %s · %s to %s", plural(m$n, "reading"), m$cadence$every,
                                                fmt_stamp(m$from, m$cadence), fmt_stamp(m$to, m$cadence))))
  })

  output$detect_side <- renderUI({
    res <- full_result()
    if (is.null(res)) return(NULL)
    m <- res$meta
    ch <- chance_prose(chance(), m$n)
    tagList(
      tags$p(class = "chance", if (is.null(ch)) "The chance check is working." else ch),
      tags$p(summary_line()),
      tags$table(class = "kv-table",
        tags$tr(tags$td("Method that ran"), tags$td(m$method_label)),
        tags$tr(tags$td("Usual variation"), tags$td(class = "num", fmt_num(m$scale))),
        tags$tr(tags$td("Rhythm removed"), tags$td(if (length(m$cycles)) listing(CYCLE_NAMES[m$cycles]) else "None")),
        tags$tr(tags$td("Rhythm explains"), tags$td(sprintf("%d percent of the movement", round(100 * m$season_share))))),
      tags$ul(class = "check-list", style = "margin-top:10px", lapply(data_check_lines(rv$check, m), tags$li)))
  })

  outputOptions(output, "source_line", suspendWhenHidden = FALSE)
  outputOptions(output, "detect_side", suspendWhenHidden = FALSE)

  # Decisions ----
  # Each arrives from the page and is checked before it is kept: the id must
  # look like one the app makes, the status must be one of four words, and a
  # note is cut to a sane length.
  id_ok <- function(id) is.character(id) && length(id) == 1 && grepl("^ev-(spike|dip|run|shift)-m?[0-9]{1,13}$", id)

  observeEvent(input$decision, {
    d <- input$decision
    if (!id_ok(d$id) || !isTRUE(d$status %in% names(STATUS_WORDS))) return(NULL)
    note <- if (is.character(d$note) && length(d$note) == 1) substr(gsub("[\r]", "", d$note), 1, 4000) else ""
    cur <- rv$decisions
    if (d$status == "new" && !nzchar(note)) cur[[d$id]] <- NULL
    else cur[[d$id]] <- list(status = d$status, note = note)
    rv$decisions <- cur
  })

  # The page says which event is in focus, so Add as a known event can
  # start from that event's time.
  observeEvent(input$focus_event, { if (id_ok(input$focus_event)) rv$focus <- input$focus_event })

  # Known events ----
  # Known events. Each is checked before it is kept: a label of at most two
  # hundred characters with no control characters, a start time that reads
  # as a time, and an end, if given, after the start.
  add_known_modal <- function(start = "", label = "") {
    showModal(modalDialog(title = NULL, easyClose = TRUE,
      footer = tagList(modalButton("Cancel"), actionButton("known_ok", "Add it", class = "btn btn-primary")),
      h2("Add a known event"),
      tags$p(class = "modal-lede", "Something you already know happened, such as a deploy, a holiday, or a price change."),
      textInput("known_label", "What happened", value = label, placeholder = "Deploy of version 2.3", width = "100%"),
      div(class = "data-grid",
        textInput("known_start", "When it started", value = start, placeholder = "2026-06-02 23:00", width = "100%"),
        textInput("known_end", "When it ended, if it lasted", placeholder = "Leave empty for a moment", width = "100%")),
      tags$p(class = "hint", "Times are read as written in the file, in the same clock as the readings.")))
  }
  observeEvent(input$add_known, add_known_modal())
  observeEvent(input$known_from_event, {
    res <- full_result(); id <- input$known_from_event$id
    if (is.null(res) || !id_ok(id)) return(NULL)
    i <- match(id, res$events$id)
    if (is.na(i)) return(NULL)
    add_known_modal(format(res$series$stamp[res$events$start[i]], "%Y-%m-%d %H:%M", tz = "UTC"))
  })
  observeEvent(input$known_ok, {
    lab <- trimws(substr(gsub("[[:cntrl:]]", " ", input$known_label %||% ""), 1, 200))
    st <- parse_times(input$known_start %||% "")$t
    en <- if (nzchar(trimws(input$known_end %||% ""))) parse_times(input$known_end)$t else as.POSIXct(NA)
    if (!nzchar(lab) || length(st) != 1 || is.na(st)) {
      showNotification("A label and a readable start time are both needed, such as 2026-06-02 23:00.", type = "warning")
      return(NULL)
    }
    if (!is.na(en) && en < st) en <- as.POSIXct(NA)
    k <- rbind(rv$known, data.frame(start = st, end = en, label = lab, stringsAsFactors = FALSE))
    rv$known <- k[order(k$start), , drop = FALSE]
    removeModal()
  })
  observeEvent(input$known_remove, {
    i <- suppressWarnings(as.integer(input$known_remove$index))
    if (length(i) != 1 || is.na(i) || i < 1 || i > nrow(rv$known)) return(NULL)
    rv$known <- rv$known[-i, , drop = FALSE]
  })
  observeEvent(input$known_file, {
    f <- input$known_file
    out <- read_known_file(f$datapath, f$name)
    if (!isTRUE(out$ok)) { showNotification(out$why, type = "error"); return(NULL) }
    k <- rbind(rv$known, out$known)
    k <- k[!duplicated(paste(as.numeric(k$start), k$label)), , drop = FALSE]
    rv$known <- utils::head(k[order(k$start), , drop = FALSE], 2000)
    showNotification(sprintf("%s added%s.", plural(nrow(out$known), "known event"),
      if (out$dropped > 0) sprintf(", and %s without a time or label left out", plural(out$dropped, "row")) else ""),
      type = "message")
  })

  # Saved reviews ----
  # A saved review applies its decisions and known events once its data is
  # loaded. A fingerprint mismatch is said out loud rather than refused,
  # since a file with a few rows added is still worth reviewing against.
  apply_pending <- function(rec, df) {
    if (!is.na(rec$fingerprint) && !identical(rec$fingerprint, series_fingerprint(df))) {
      showNotification("This data is not quite the series the review was written about, so some decisions may not find their events.",
                       type = "warning", duration = 12)
    }
    rv$known <- rec$known; rv$decisions <- rec$decisions; rv$model_notes <- rec$model_notes
    rv$pending <- NULL
  }

  # Opening a saved review restores the settings first, then the data. A
  # sample reopens by itself; a file is asked for, because a review holds
  # no readings.
  observeEvent(input$review_file, {
    rec <- read_review_file(input$review_file$datapath)
    if (!isTRUE(rec$ok)) {
      showModal(modalDialog(title = "That review could not be opened", rec$why, easyClose = TRUE, footer = modalButton("Close")))
      return(NULL)
    }
    st <- rec$settings
    updateRadioButtons(session, "method", selected = st$method)
    updateSliderInput(session, "sens", value = st$sens)
    updateSliderInput(session, "penalty", value = st$penalty)
    updateSelectInput(session, "cycle", selected = st$cycle)
    if (rec$source$kind == "sample" && !is.na(rec$source$sample)) {
      s <- SAMPLES[[rec$source$sample]]
      rv$table <- NULL
      start_series(s$make(), list(kind = "sample", sample = rec$source$sample, name = s$title))
      apply_pending(rec, s$make())
      return(NULL)
    }
    rv$pending <- rec
    if (!is.null(rv$df) && identical(series_fingerprint(rv$df), rec$fingerprint)) {
      apply_pending(rec, rv$df)
      session$sendCustomMessage("show-view", "review")
      return(NULL)
    }
    rv$columns <- rec$columns
    showModal(modalDialog(title = NULL, easyClose = TRUE, footer = modalButton("Not now"),
      h2("Now open its data"),
      tags$p(class = "modal-lede", sprintf(
        "The review holds your decisions and notes but not the readings. Open %s, the file it was written about, and the review will pick up where it stopped.",
        if (is.na(rec$source$name)) "the data file" else rec$source$name)),
      tags$label(class = "btn btn-primary file-btn", "Choose the data file",
        tags$input(id = "pending_file", type = "file", accept = paste(file_accept(), collapse = ","),
                   `aria-label` = "Choose the data file for this review"))))
  })

  observeEvent(input$pending_file, {
    f <- input$pending_file
    rt <- read_table_file(f$datapath, f$name)
    if (!isTRUE(rt$ok)) { showNotification(rt$why, type = "error"); return(NULL) }
    rv$table <- rt$df; rv$file_name <- f$name; rv$guess <- guess_columns(rt$df)
    cols <- rv$columns
    built <- if (!is.null(cols) && isTRUE(cols$time %in% names(rt$df)) && isTRUE(cols$value %in% names(rt$df))) {
      build_series(rt$df, cols$time, cols$value, cols$split, cols$split_value, cols$duplicates)
    } else NULL
    if (isTRUE(built$ok)) {
      removeModal()
      rec <- rv$pending
      start_series(built$df, list(kind = "file", name = f$name), cols, built$check)
      apply_pending(rec, built$df)
    } else {
      show_data_modal()
    }
  })

  # Exports ----
  # File names come from the source name, reduced to letters, digits, and
  # hyphens, with the date, so repeated exports sort by day and never carry
  # a character a file system would refuse.
  stamp_name <- function(ext) function() paste0(file_base(), "-", format(Sys.Date(), "%Y%m%d"), ext)

  report_html <- function() {
    res <- full_result(); req(res)
    build_report(res, res$events, rv$decisions, rv$model_notes, rv$known, rv$source$name,
                 data_check_lines(rv$check, res$meta), chance_prose(chance(), res$meta$n),
                 summary_line(), rv$model_summary)
  }
  output$dl_report <- downloadHandler(stamp_name("-report.html"), function(file) writeLines(report_html(), file, useBytes = TRUE))
  output$dl_report_done <- downloadHandler(stamp_name("-report.html"), function(file) writeLines(report_html(), file, useBytes = TRUE))
  output$dl_events <- downloadHandler(stamp_name("-events.csv"), function(file) {
    res <- full_result(); req(res)
    utils::write.csv(events_table(res, res$events, rv$decisions, rv$model_notes), file, row.names = FALSE, fileEncoding = "UTF-8")
  })
  output$dl_series <- downloadHandler(stamp_name("-series.csv"), function(file) {
    res <- full_result(); req(res)
    utils::write.csv(clean_series_table(res), file, row.names = FALSE)
  })
  output$dl_script <- downloadHandler(stamp_name(".R"), function(file) {
    res <- full_result(); req(res)
    writeLines(build_r_script(res$meta, rv$source$name %||% "data"), file, useBytes = TRUE)
  })
  output$dl_review <- downloadHandler(stamp_name("-review.json"), function(file) {
    req(rv$df)
    s <- settings()
    rec <- review_record(source = rv$source, fingerprint = series_fingerprint(rv$df), columns = rv$columns,
                         settings = list(method = s$method, sens = s$sens, penalty = s$penalty, cycle = s$cycle),
                         known = rv$known, decisions = rv$decisions, model_notes = rv$model_notes)
    jsonlite::write_json(rec, file, auto_unbox = TRUE, pretty = TRUE, null = "null", na = "null")
  })

  # Help and Settings ----
  observeEvent(input$open_help, {
    showModal(modalDialog(title = NULL, size = "xl", easyClose = TRUE, footer = modalButton("Close"),
                          h2("Help"), help_body()))
  })

  # Settings. Appearance and color are kept in this browser by the page;
  # the model address and name are kept in the app's own configuration
  # folder, because they belong to the machine rather than to a browser.
  observeEvent(input$open_settings, {
    showModal(modalDialog(title = NULL, size = "l", easyClose = TRUE, footer = modalButton("Close"),
      h2("Settings"),
      div(class = "settings-group",
        div(class = "settings-label", "Appearance"),
        div(class = "seg", role = "group", `aria-label` = "Appearance",
          tags$button(type = "button", `data-theme-choice` = "dark", `aria-pressed` = "true", "Dark"),
          tags$button(type = "button", `data-theme-choice` = "light", `aria-pressed` = "false", "Light"))),
      div(class = "settings-group",
        div(class = "settings-label", "Color settings"),
        div(class = "palette-list", role = "radiogroup", `aria-label` = "Color settings",
          lapply(PALETTE_NAMES, function(p) {
            tags$button(type = "button", class = "palette-choice", role = "radio", `data-palette` = p,
              `aria-checked` = if (p == "standard") "true" else "false",
              span(class = "pc-name", PALETTE_LABELS[[p]][1]), span(class = "pc-note", PALETTE_LABELS[[p]][2]),
              palette_swatch(p))
          })),
        tags$p(class = "hint", "Deuteranopia and protanopia are separate settings because the two lose the red to green axis differently: under protanopia the red end also darkens, so colors that stay apart for one can collapse for the other.")),
      div(class = "settings-group",
        div(class = "settings-label", "Local model"),
        textInput("ollama_url", "Address", value = isolate(pref_url()), width = "100%"),
        textInput("ollama_model", "Model name", value = isolate(pref_model()), width = "100%"),
        tags$p(class = "hint", "Local model in the header sets one up.")),
      div(class = "settings-group",
        div(class = "settings-label", "Tour"),
        tags$button(type = "button", id = "show-tour", class = "btn", "Take the short tour again")),
      tags$p(class = "colophon", paste0(APP_NAME, " ", APP_VERSION,
        ". Built with R and Shiny. Copyright 2026 Abhik Roy, released under the PolyForm Noncommercial License 1.0.0."))))
  })

  observeEvent(input$ollama_url, {
    if (!valid_model_address(input$ollama_url)) return(NULL)
    pref_url(input$ollama_url)
    write_prefs(list(ollama_url = input$ollama_url))
    if (!is_local_address(input$ollama_url)) {
      showNotification("That address is another computer, not this one. Anything sent to the model would leave this machine. Use localhost to keep it here.",
                       type = "warning", duration = 12)
    }
    check_model()
  }, ignoreInit = TRUE)
  observeEvent(input$ollama_model, {
    if (!valid_model_name(input$ollama_model)) return(NULL)
    pref_model(input$ollama_model)
    write_prefs(list(ollama_model = input$ollama_model))
    check_model()
  }, ignoreInit = TRUE)

  # Local model use ----
  # The model is asked only about the analysis: the summary, the events with
  # their sizes and times, the agreement ratings, and the reviewer's own
  # decisions and notes. The readings themselves are never sent.
  model_ready <- reactiveVal(FALSE)
  check_model <- function() {
    st <- tryCatch(ollama_status(isolate(pref_url())), error = function(e) list(running = FALSE, models = character(0)))
    want <- isolate(pref_model())
    model_ready(isTRUE(st$running) && any(st$models == want | sub(":.*$", "", st$models) == sub(":.*$", "", want)))
  }
  check_model()

  analysis_context <- function(res) {
    ev <- res$events; m <- res$meta
    lines <- if (nrow(ev)) vapply(seq_len(nrow(ev)), function(i) {
      e <- ev[i, ]; d <- decision_of(rv$decisions, e$id)
      paste0("- ", event_title(e$type, e$direction), " at ", fmt_stamp(res$series$stamp[e$peak], m$cadence),
             ", ", fmt_mult(e$size), " times the usual variation, agreement ", e$rating,
             if (nzchar(e$known)) paste0(", matches known event: ", e$known) else "",
             ". Reviewer decision: ", STATUS_WORDS[[d$status]],
             if (nzchar(d$note)) paste0(". Reviewer note: ", d$note) else "")
    }, "") else "- none"
    paste0("Series: ", rv$source$name, ". ", summary_line(), "\nMethod: ", m$method_label,
           ". Events are readings more than ", m$sens, " times the usual variation from the expected level.\n",
           "Events (", nrow(ev), "):\n", paste(lines, collapse = "\n"))
  }

  # Every model call shows progress and returns an answer or a reason, never
  # an error, since a missing model is an ordinary state for this app.
  run_model <- function(prompt, what) {
    withProgress(message = what, value = 0.5, ask_model(prompt, pref_url(), pref_model()))
  }

  observeEvent(input$ask_event, {
    res <- full_result(); id <- input$ask_event$id
    if (is.null(res) || !id_ok(id)) return(NULL)
    i <- match(id, res$events$id)
    if (is.na(i)) return(NULL)
    e <- res$events[i, ]
    prompt <- paste0("You are helping someone review one unusual moment in an operational time series taken ",
      res$meta$cadence$every, ". The event: ", event_prose(e, res$series, res$meta),
      if (nzchar(e$known)) paste0(" It lines up with a known event: ", e$known, ".") else "",
      " In three short sentences, name the two or three most common causes of an event like this and one check ",
      "a reviewer could run next. Plain language, no preamble, no markdown, no numbers that are not given above.")
    out <- run_model(prompt, "Asking the local model")
    if (isTRUE(out$ok)) {
      notes <- rv$model_notes; notes[[id]] <- list(model = pref_model(), text = out$text); rv$model_notes <- notes
    }
    session$sendCustomMessage("event-note", list(id = id, ok = isTRUE(out$ok), model = pref_model(),
                                                 text = if (isTRUE(out$ok)) out$text else out$message))
  })

  # The model card appears only once a model is answering, so a review
  # without one shows nothing that cannot be used.
  output$model_card <- renderUI({
    if (!model_ready()) return(NULL)
    summary <- rv$model_summary
    div(class = "pane", id = "model-card",
      div(class = "pane-title", span("Local model"), span(class = "hint", pref_model())),
      tags$p(class = "hint", "Reads the analysis, your decisions, and your notes, never the readings. Everything here is written by the model and labeled so."),
      div(class = "btn-cluster",
        actionButton("model_summary", "Summarize the review", class = "btn"),
        actionButton("model_incident", "Draft an incident note", class = "btn")),
      if (!is.null(summary)) div(class = "model-note",
        span(class = "model-tag", paste(summary$kind, "from", summary$model)), summary$text),
      div(class = "chat-log", lapply(rv$chat, function(turn)
        div(class = paste("chat-turn", turn$who), turn$text))),
      div(class = "chat-row",
        textInput("chat_q", NULL, placeholder = "Ask about this review, such as which event matters most", width = "100%"),
        actionButton("chat_send", "Ask", class = "btn btn-primary")))
  })

  observeEvent(input$model_summary, {
    res <- full_result(); req(res)
    out <- run_model(paste0("You are reading an anomaly review. Using only the information below, write three or four ",
      "sentences for a busy colleague: which events matter most and why, what the reviewer concluded, and whether ",
      "anything still needs attention. Plain language, no preamble, no markdown.\n\n", analysis_context(res)),
      "Summarizing the review")
    rv$model_summary <- if (isTRUE(out$ok)) list(kind = "Summary", model = pref_model(), text = out$text) else
      list(kind = "No answer", model = pref_model(), text = out$message)
  })
  observeEvent(input$model_incident, {
    res <- full_result(); req(res)
    out <- run_model(paste0("You are writing a short incident note from an anomaly review. Write four short paragraphs ",
      "with no markdown: what was observed, when and how large, the likely causes given the reviewer's notes, and a ",
      "next step. Ground every claim in the information below and do not invent specifics.\n\n", analysis_context(res)),
      "Drafting an incident note")
    rv$model_summary <- if (isTRUE(out$ok)) list(kind = "Draft incident note", model = pref_model(), text = out$text) else
      list(kind = "No answer", model = pref_model(), text = out$message)
  })
  # Questions keep the last four exchanges as context, enough for a follow
  # up question and short enough that a small model keeps up.
  observeEvent(input$chat_send, {
    res <- full_result(); req(res)
    q <- trimws(substr(input$chat_q %||% "", 1, 1000))
    if (!nzchar(q)) return(NULL)
    history <- utils::tail(rv$chat, 8)
    hist_text <- paste(vapply(history, function(t) paste0(if (t$who == "you") "Question: " else "Answer: ", t$text), ""), collapse = "\n")
    out <- run_model(paste0("You are answering a question about one anomaly review. Use only the information below. ",
      "If the answer is not there, say so plainly. Under 80 words, no markdown.\n\n", analysis_context(res),
      if (nzchar(hist_text)) paste0("\n\nEarlier in this conversation:\n", hist_text) else "",
      "\n\nQuestion: ", q), "Asking the local model")
    rv$chat <- c(rv$chat, list(list(who = "you", text = q)),
                 list(list(who = "model", text = if (isTRUE(out$ok)) out$text else out$message)))
    updateTextInput(session, "chat_q", value = "")
  })

  # Local model setup, in three steps. Which step a reader is on is a fact
  # about the machine, computed from what is installed and running rather
  # than remembered.
  setup_note <- reactiveVal(NULL)
  machine <- reactiveVal(NULL)
  setup_tick <- reactiveVal(0)
  runtime_now <- reactive({ setup_tick(); runtime_state(pref_url()) })

  show_models_modal <- function() {
    showModal(modalDialog(title = NULL, size = "l", easyClose = TRUE, footer = modalButton("Close"),
      h2("Set up a local language model"),
      tags$p(class = "modal-lede", paste0(
        "Optional. A model can suggest causes, summarize a review, and draft an incident note. It never changes a number, nothing in ",
        APP_NAME, " depends on one, and everything below happens on this machine.")),
      uiOutput("model_setup")))
  }
  observeEvent(input$open_models, show_models_modal())

  output$model_setup <- renderUI(model_setup_ui(runtime_now(), input$setup_route %||% prefs$setup_route,
                                                  machine(), input$pull_choice))

  observeEvent(input$setup_route, write_prefs(list(setup_route = input$setup_route)), ignoreInit = TRUE)

  # These controls act on the machine running the app, so they act only for
  # someone sitting at that machine. The address comes from the socket, not
  # from anything the page sends.
  local_client <- client_is_local(session$request)
  remote_refused <- function() {
    if (local_client) return(FALSE)
    setup_note("This copy of Nonconformity is being reached over a network, so it will not download, start, remove, or read anything on the computer serving it. Run Nonconformity on your own computer to set up a model.")
    TRUE
  }
  # R answers one request at a time, so presses that arrive during a long
  # install queue up. Anything within a minute of a run starting is dropped.
  run_started <- reactiveVal(0)
  too_soon <- function() {
    now <- as.numeric(Sys.time())
    if (now - run_started() < 60) return(TRUE)
    run_started(now)
    FALSE
  }
  after_setup <- function() { setup_tick(setup_tick() + 1); check_model() }

  observeEvent(input$scan_machine, { if (!remote_refused()) machine(machine_report()) })
  observeEvent(input$run_recheck, { setup_note(NULL); after_setup() })
  observeEvent(input$run_install, {
    if (remote_refused()) return(NULL)
    if (too_soon()) { setup_note("That is already running. A first install takes several minutes."); return(NULL) }
    withProgress(message = "Setting up the runtime", value = 0.1, {
      res <- managed_install(function(text) setProgress(detail = text))
      if (isTRUE(res$ok)) {
        started <- managed_start(pref_url(), function(text) setProgress(detail = text))
        setup_note(paste(res$message, started$message))
      } else setup_note(res$message)
    })
    run_started(0); after_setup()
  })
  observeEvent(input$run_start, {
    if (remote_refused()) return(NULL)
    if (too_soon()) { setup_note("The server is already starting. Give it a moment."); return(NULL) }
    res <- withProgress(message = "Starting the runtime", value = 0.5,
                        managed_start(pref_url(), function(text) setProgress(detail = text)))
    run_started(0); setup_note(res$message); after_setup()
  })
  observeEvent(input$use_model, {
    name <- input$pull_choice
    req(valid_model_name(name))
    pref_model(name); write_prefs(list(ollama_model = name))
    setup_note(paste(name, "is the model this app will use.")); after_setup()
  })
  observeEvent(input$run_pull, {
    if (remote_refused()) return(NULL)
    name <- input$pull_choice
    req(valid_model_name(name))
    res <- withProgress(message = paste("Downloading", name), value = 0.3,
                        pull_model(name, function(text) setProgress(detail = text)))
    setup_note(res$message)
    if (isTRUE(res$ok)) { pref_model(name); write_prefs(list(ollama_model = name)) }
    after_setup()
  })
  # Removal asks first. A download can be repeated; deleting several
  # gigabytes the reader did not mean to delete cannot be undone from here.
  observeEvent(input$drop_model, {
    name <- input$pull_choice
    req(valid_model_name(name))
    showModal(modalDialog(title = paste("Remove", name),
      "This deletes the model from the runtime's store on this machine. It can be downloaded again at any time.",
      footer = tagList(modalButton("Keep it"), actionButton("drop_model_ok", paste("Remove", name), class = "btn btn-primary"))))
  })
  observeEvent(input$drop_model_ok, {
    if (remote_refused()) return(NULL)
    name <- input$pull_choice
    req(valid_model_name(name))
    removeModal()
    res <- remove_model(name)
    setup_note(res$message); after_setup(); show_models_modal()
  })
  observeEvent(input$drop_runtime, {
    showModal(modalDialog(title = "Remove the runtime",
      "This deletes the folder this app downloaded, with every model inside it. Nothing outside that folder is touched.",
      footer = tagList(modalButton("Keep it"), actionButton("drop_runtime_ok", "Remove it", class = "btn btn-primary"))))
  })
  observeEvent(input$drop_runtime_ok, {
    if (remote_refused()) return(NULL)
    removeModal()
    res <- remove_runtime()
    setup_note(res$message); after_setup(); show_models_modal()
  })
}

shinyApp(ui, server)
