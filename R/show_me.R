# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# show_me.R
# Show me: a short guided walk through the parts of the app that a Help
# answer is about. Each step dims the window and closes a clear oval on one
# part, ringed in blue, while a pointer glides there and a card says what the
# part does, with Back, Next, and Done.
#
# The parts are named here once, with the view each one lives on, how to
# find it on screen, and one sentence about it. Help points at a part by its
# key and the browser reads the same list, so a Help answer and the walk it
# offers can never describe the same control in two ways. The walk itself
# lives in www/guide.js and the end of www/app.css.

SHOW_ME_PARTS <- list(
  ways = list(
    label = "Three ways in", view = "start", selector = ".ways", press = FALSE,
    text = "Start here. Try a sample, open a file of your own, or pick up a review you saved earlier."),
  samples = list(
    label = "Samples", view = "start", selector = "#way-sample", press = TRUE,
    text = "Four series with events planted at known moments, so you can watch a review work before trusting it with your own data."),
  file = list(
    label = "Your own file", view = "start", selector = "#way-file", press = FALSE,
    text = "CSV, tab separated, Excel, SPSS, or Stata. The app guesses which columns hold the times and the readings, and you confirm."),
  resume = list(
    label = "Continue a review", view = "start", selector = "#way-resume", press = FALSE,
    text = "A saved review holds your decisions, notes, known events, and settings. Open it to carry on where you stopped."),
  source = list(
    label = "What is loaded", view = "review", selector = ".source", press = FALSE,
    text = "The series under review, how many readings it has, and how often they were taken. Data opens the column choices and the data check."),
  overview = list(
    label = "What was found", view = "review", selector = "#overview", press = FALSE,
    text = "How many moments stood out and of what kind, how far the review has come, the event to start with, and how many readings this setting would flag on quiet data."),
  detect = list(
    label = "Detection", view = "review", selector = "#toggle-detect", press = TRUE,
    text = "The method, how far a reading must sit from its usual level before it counts, and which rhythms to remove. The chance check beside them says how many flags this setting would raise on quiet data."),
  queue = list(
    label = "The queue", view = "review", selector = "#queue", press = FALSE,
    text = "Every event, heaviest first, with its size, a small picture of the moment, how well the checks agree, and your decision. Show filters by decision and Order sorts by size or time."),
  chart = list(
    label = "The chart", view = "review", selector = "#chart-card", press = FALSE,
    text = "The series, its expected range, and one marker per event, each kind in its own shape. Press a marker to bring its event into focus."),
  focus = list(
    label = "The event in focus", view = "review", selector = "#focus-card", press = FALSE,
    text = "A close up of the readings around the moment, then what happened in plain words, with the reading, the expected level, and the size of the departure."),
  agreement = list(
    label = "Agreement", view = "review", selector = ".agree", press = FALSE,
    text = "Whether the other methods see the same moment, how far past the line it sits, and for a level change, whether it holds when twice the proof is demanded."),
  decide = list(
    label = "Your decision", view = "review", selector = ".decide-row", press = FALSE,
    text = "Confirm a real problem, mark something you expected, or dismiss a false alarm. The keys C, E, and D do the same, and J and K move through the queue."),
  note = list(
    label = "Notes", view = "review", selector = "#focus-note", press = FALSE,
    text = "Write what you found. Notes travel with the event into the report and the saved review."),
  known = list(
    label = "Known events", view = "review", selector = "#known-card", press = FALSE,
    text = "Deploys, holidays, and anything else you already know about. An event that lines up with one is labeled with it."),
  export = list(
    label = "Take it with you", view = "review", selector = "#export-menu", press = TRUE,
    text = "A written report, the events as a spreadsheet, an R script that reruns the analysis, and a saved review to open later."),
  models = list(
    label = "Local model", view = NA, selector = "#open_models", press = TRUE,
    text = "Sets up an optional model on this computer that can suggest causes, summarize a review, and draft an incident note. Nothing leaves the machine."),
  settings = list(
    label = "Settings", view = NA, selector = "#open_settings", press = TRUE,
    text = "Light and dark modes and five color settings, including settings for color vision differences.")
)

# The list as the browser reads it, set on the window before any other
# script runs. toJSON escapes every string, and a closing script tag inside
# the JSON is broken up the way JSON allows, so no sentence can end the
# script early.
show_me_script <- function(parts = SHOW_ME_PARTS) {
  wire <- lapply(parts, function(part) {
    list(label = part$label, tab = if (is.na(part$view)) NULL else part$view,
         selector = part$selector, text = part$text, press = isTRUE(part$press))
  })
  json <- jsonlite::toJSON(wire, auto_unbox = TRUE, null = "null")
  json <- gsub("</", "<\\/", json, fixed = TRUE)
  tags$script(HTML(paste0("window.NC_SHOW_ME = ", json, ";")))
}

# One button that walks through the parts a Help answer is about, with what
# it covers written beside it, so a reader knows what the press will do. An
# unknown key stops the app at start rather than giving a dead button.
show_me_button <- function(keys) {
  missing <- setdiff(keys, names(SHOW_ME_PARTS))
  if (length(missing)) stop("Show me has no part named ", paste(missing, collapse = ", "))
  labels <- vapply(SHOW_ME_PARTS[keys], `[[`, "", "label")
  parts <- if (length(labels) > 1) {
    paste0(length(labels), " steps: ", paste(labels, collapse = ", "))
  } else labels
  div(class = "show-me",
    tags$button(type = "button", class = "show-me-link",
      `data-show-me` = paste(keys, collapse = " "),
      tags$span(class = "show-me-dot", `aria-hidden` = "true"), "Show me"),
    tags$span(class = "show-me-parts", parts))
}
