# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# setup.R
# The local model setup dialog, in three numbered steps: how to get the
# runtime, getting it running, and picking a model. Which step is current is
# worked out from what is installed and answering on the machine, not
# remembered, so the dialog is right even after something changed outside
# the app. This is the same three step setup the other apps in the portfolio
# use, with model descriptions written for this app's jobs.

model_setup_ui <- function(st, route, rep, picked) {

  opts <- model_options()
  # Each step is done, almost done, current, or waiting, read from the
  # machine: the runtime is done when it answers, and the model step waits
  # until there is a runtime to download into.
  state_of <- c(route = "done",
    runtime = if (st$running) "done" else if (st$installed) "part" else "now",
    model = if (length(st$models) > 0) "done" else if (st$installed) "now" else "wait")
  step <- function(number, key, title, body) {
    s <- state_of[[key]]
    div(class = paste0("setup-step is-", s),
      div(class = "step-head", span(class = "step-number", number), h3(title),
        span(class = "step-state", switch(s, done = "Done", part = "Almost", wait = "Waiting", "Now"))),
      div(class = "step-body", body))
  }
  # One line at the top says what is true right now, before any step.
  status_line <- if (st$running) {
    div(class = "setup-status", tags$strong("A runtime is answering on this machine."),
      span(if (length(st$models)) paste("Models present:", paste(st$models, collapse = ", "))
           else "No model has been downloaded into it yet."))
  } else if (st$installed) {
    div(class = "setup-status", tags$strong("The runtime is installed but not answering."), span("Starting it takes a few seconds."))
  } else {
    div(class = "setup-status", tags$strong("No runtime found on this machine."), span("Nothing is installed and nothing has been downloaded."))
  }
  # Two routes, and the choice is the reader's. The guided route runs
  # nothing; the managed route downloads into the app's own folder only.
  route_body <- tagList(
    radioButtons("setup_route", NULL,
      choiceNames = list("Use Ollama installed on this computer. The app checks for it and tells you what to run.",
                         "Let the app download Ollama into its own folder and run it from there."),
      choiceValues = c("guided", "managed"), selected = route),
    tags$p(class = "step-note", if (identical(route, "managed"))
      "Nothing is installed into the system, and deleting that one folder undoes all of it."
      else "The app runs nothing on your behalf in this route. It only checks whether the runtime has appeared."))
  # Getting the runtime running. The managed route can install, start, and
  # remove its own copy; the guided route gives the one command to run and a
  # way to check again, and starts an installed copy that is not running.
  runtime_body <- if (identical(route, "managed") && st$managed_available) {
    tagList(
      tags$p(if (is.na(st$managed_path))
        "A one time download from the vendor's release page, checked against the checksum published with it before it is opened."
        else paste("Installed in this app's own folder at", st$managed_path, "and removable from here.")),
      div(class = "btn-cluster",
        if (is.na(st$managed_path)) actionButton("run_install", "Download and install", class = "btn btn-primary"),
        actionButton("run_start", "Start it", class = "btn"),
        actionButton("run_recheck", "Check again", class = "btn"),
        if (!is.na(st$managed_path)) actionButton("drop_runtime", "Remove the runtime", class = "btn btn-quiet")))
  } else if (identical(route, "managed")) {
    tagList(tags$p(paste("A managed runtime is not offered on", st$platform$label, "yet. The first route works everywhere.")),
      div(class = "btn-cluster", actionButton("run_recheck", "Check again", class = "btn")))
  } else {
    tagList(tags$p("On this machine that is one line in a terminal:"),
      tags$code(class = "pull-line", st$command),
      div(class = "btn-cluster",
        if (st$installed && !st$running) actionButton("run_start", "Start it", class = "btn"),
        actionButton("run_recheck", "Check again", class = "btn")))
  }
  # Picking a model. The machine check is offered, never run unasked, and
  # says exactly what it reads. Once run, each model card says whether it
  # fits this machine, and the largest comfortable model is suggested.
  fits <- if (is.null(rep)) NULL else model_fit(rep)
  picked <- picked %||% (if (is.null(rep)) "" else recommended_model(rep))
  model_body <- tagList(
    if (is.null(rep)) {
      div(class = "setup-scan",
        tags$p("The app can check this computer so the list says which models will run well here. It reads the operating system, the memory, the core count, and whether a graphics processor is present. Nothing else, and nothing leaves this machine."),
        actionButton("scan_machine", "Check this computer", class = "btn"))
    } else {
      div(class = "setup-scan",
        tags$p(sprintf("%s, %s of memory, %s cores%s.", rep$os,
          if (is.finite(rep$ram_gb)) paste0(rep$ram_gb, " GB") else "an unknown amount",
          if (is.finite(rep$cores)) rep$cores else "an unknown number of",
          if (isTRUE(rep$accelerated)) ", with graphics acceleration" else "")),
        tags$p(tags$strong(paste("Suggested here:", recommended_model(rep)))))
    },
    div(class = "model-grid", role = "radiogroup", `aria-label` = "Choose a model",
      lapply(seq_along(opts), function(i) {
        m <- opts[[i]]
        fit <- if (is.null(fits)) NULL else fits[i]
        chosen <- identical(picked, m$id)
        held <- any(sub(":.*$", "", st$models) == m$id)
        tags$button(type = "button",
          class = paste0("model-card", if (!is.null(fit)) paste0(" fit-", gsub(" ", "-", fit)), if (chosen) " selected"),
          role = "radio", `aria-checked` = if (chosen) "true" else "false",
          onclick = sprintf("Shiny.setInputValue('pull_choice', '%s', {priority: 'event'})", m$id),
          h4(m$name),
          div(class = "card-flags", if (!is.null(fit)) span(fit), if (held) span("Already downloaded")),
          tags$ul(tags$li(m$download), tags$li(m$memory), tags$li(m$speed)),
          tags$p(tags$strong("Good for: "), m$good),
          tags$p(tags$strong("The catch: "), m$tradeoff))
      })),
    # A model already downloaded is used, not downloaded again, and can be
    # removed from here to give the disk back.
    if (st$installed) {
      already <- nzchar(picked) && any(sub(":.*$", "", st$models) == picked)
      div(class = "btn-cluster",
        if (already) actionButton("use_model", paste("Use", picked), class = "btn btn-primary")
        else actionButton("run_pull", if (nzchar(picked)) paste("Download", picked) else "Pick a model above",
                          class = if (nzchar(picked)) "btn btn-primary" else "btn",
                          disabled = if (nzchar(picked)) NULL else NA),
        if (already) actionButton("drop_model", paste("Remove", picked), class = "btn btn-quiet"))
    } else tags$p(class = "step-note", "A model can be downloaded here once a runtime exists."))
  tagList(status_line,
    div(class = "step-stack",
      step("1", "route", "Choose how to set it up", route_body),
      step("2", "runtime", "Get the runtime running", runtime_body),
      step("3", "model", "Pick and download a model", model_body)),
    if (!is.null(setup_note())) div(class = "setup-note", role = "status", setup_note()))
  }
