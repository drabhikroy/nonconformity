# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# models.R
# The optional local language model: which models are offered, the settings
# that outlive a session, and the requests the app sends a model.
#
# A model here has narrow jobs. It suggests likely causes for one event,
# summarizes a finished review, drafts an incident note, and answers
# questions about the analysis. It is given the analysis, never the readings
# themselves, it never produces or changes a number, and everything it
# writes is labeled with its name and kept apart from the computed text.

# The models offered in setup, smallest first, each with what it is good at
# and what it costs for these jobs in particular, rather than as general
# reviews of the models.
model_options <- function() {
  list(
    list(
      id = "llama3.2", min_ram = 8,
      name = "Llama 3.2 (3B)",
      download = "About a 2 GB download",
      memory = "Comfortable on 8 GB of memory",
      speed = "Fast, a note in a few seconds",
      good = "The best first pick. Quick enough to ask about every event in a long review.",
      tradeoff = "Plain and sometimes generic about causes. Leans on the event type more than the context."),
    list(
      id = "gemma3", min_ram = 8,
      name = "Gemma 3 (4B)",
      download = "About a 3 GB download",
      memory = "Comfortable on 8 GB of memory",
      speed = "Fast",
      good = "Natural phrasing for its size, which suits incident notes that other people will read.",
      tradeoff = "A larger download than Llama 3.2 for a similar depth of reasoning."),
    list(
      id = "qwen2.5", min_ram = 16,
      name = "Qwen 2.5 (7B)",
      download = "About a 4.5 GB download",
      memory = "Happiest with 16 GB of memory",
      speed = "Moderate",
      good = "Careful with numbers and timing, so it tends to keep sizes and times straight when it summarizes.",
      tradeoff = "Can read stiff. Slow on machines with 8 GB."),
    list(
      id = "llama3.1", min_ram = 16,
      name = "Llama 3.1 (8B)",
      download = "About a 4.7 GB download",
      memory = "Happiest with 16 GB of memory",
      speed = "Moderate",
      good = "The most thoughtful suggestions about operational causes, and the best answers to open questions.",
      tradeoff = "The largest download here, and the slowest on modest machines.")
  )
}

# Preferences. Read once when a session starts and written whenever one of
# them changes, so an address or a model is set once rather than every time.
# They belong to the machine rather than to any analysis, so they live in the
# configuration folder R provides for this app.
prefs_path <- function() file.path(app_dir("config"), "preferences.json")

default_prefs <- function() {
  list(ollama_url = "http://localhost:11434", ollama_model = "llama3.2",
       palette = "standard", theme = "dark", setup_route = "guided")
}

# Each stored value is checked for the shape it must have before it is used,
# because the palette becomes a class name in the page and the address and
# model name are handed to curl and to another program.
pref_value_ok <- function(key, value) {
  switch(key,
    ollama_url = valid_model_address(value),
    ollama_model = valid_model_name(value),
    palette = value %in% PALETTE_NAMES,
    theme = value %in% c("dark", "light"),
    setup_route = value %in% c("guided", "managed"),
    FALSE)
}

# A missing or damaged file gives the defaults, because a preference is never
# important enough to stop the app starting. Unknown keys are dropped, so a
# file from another version cannot add a setting this one does not know.
read_prefs <- function() {
  path <- prefs_path()
  defaults <- default_prefs()
  if (!file.exists(path)) return(defaults)
  parsed <- tryCatch(jsonlite::read_json(path, simplifyVector = TRUE),
                     error = function(e) NULL)
  if (!is.list(parsed)) return(defaults)
  for (key in names(defaults)) {
    value <- parsed[[key]]
    if (!is.null(value) && length(value) == 1 && !is.na(value) &&
        pref_value_ok(key, as.character(value))) {
      defaults[[key]] <- as.character(value)
    }
  }
  defaults
}

write_prefs <- function(values) {
  current <- read_prefs()
  for (key in names(values)) {
    value <- values[[key]]
    if (key %in% names(current) && !is.null(value) && length(value) == 1 &&
        !is.na(value) && pref_value_ok(key, as.character(value))) {
      current[[key]] <- as.character(value)
    }
  }
  tryCatch({
    jsonlite::write_json(current, prefs_path(), auto_unbox = TRUE, pretty = TRUE)
    invisible(TRUE)
  }, error = function(e) invisible(FALSE))
}

# Sends one prompt to the model and returns its answer, or a sentence saying
# why there is none. Every failure is an answer rather than an error, because
# a missing model is an ordinary state for this app.
ask_model <- function(prompt, base_url, model) {
  if (!valid_model_address(base_url)) {
    return(list(ok = FALSE, message = "The model address in Settings is not a web address, so nothing was sent. It should look like http://localhost:11434."))
  }
  if (!valid_model_name(model)) {
    return(list(ok = FALSE, message = "The model name in Settings is not one a model server would recognize."))
  }
  if (!requireNamespace("curl", quietly = TRUE)) {
    return(list(ok = FALSE, message = "The curl package is not installed, so the app cannot reach a local model. Run install.packages(\"curl\") in R."))
  }
  body <- jsonlite::toJSON(list(model = model, prompt = prompt, stream = FALSE),
                           auto_unbox = TRUE)
  h <- curl::new_handle()
  curl::handle_setopt(h, post = TRUE, postfields = body, timeout = 90,
                      connecttimeout = 5)
  curl::handle_setheaders(h, "Content-Type" = "application/json")
  out <- tryCatch(curl::curl_fetch_memory(paste0(sub("/+$", "", base_url), "/api/generate"), h),
                  error = function(e) NULL)
  if (is.null(out) || out$status_code != 200) {
    return(list(ok = FALSE, message = "No local model answered. Open Local model in the header to check that one is installed and running."))
  }
  parsed <- tryCatch(jsonlite::fromJSON(rawToChar(out$content)), error = function(e) NULL)
  if (is.null(parsed) || !is.character(parsed$response) || !nzchar(parsed$response)) {
    return(list(ok = FALSE, message = "The local model answered in a form this app could not read."))
  }
  list(ok = TRUE, text = strip_preamble(trimws(parsed$response)))
}

# Models often open by announcing what they are about to do, despite being
# told not to. A first paragraph that is one short sentence ending in a colon
# is that announcement, a narrow enough shape to remove without touching a
# real finding.
strip_preamble <- function(text) {
  parts <- strsplit(text, "\n[[:space:]]*\n")[[1]]
  if (length(parts) > 1 && nchar(parts[1]) < 160 && grepl(":\\s*$", parts[1])) {
    parts <- parts[-1]
  }
  paste(parts, collapse = "\n\n")
}
