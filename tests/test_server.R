# test_server.R
# The real server function, run with simulated inputs. These checks cover
# what lives between the engine and the page: loading samples and files,
# holding settings to their ranges, checking every decision and known event
# the page sends, reopening a saved review, writing each export, and
# refusing machine level actions to anyone not sitting at the machine.

suppressPackageStartupMessages(library(shiny))
app_env <- new.env()
sys.source("app.R", envir = app_env)
server <- app_env$server

ok <- 0; bad <- 0
check <- function(label, cond) {
  if (isTRUE(cond)) { ok <<- ok + 1; cat("ok    ", label, "\n", sep = "") }
  else { bad <<- bad + 1; cat("FAIL  ", label, "\n", sep = "") }
}
# Preferences are written to a folder of their own for the test run, so a
# developer's real settings are never read or changed.
Sys.setenv(R_USER_CONFIG_DIR = tempfile("cfg"), R_USER_DATA_DIR = tempfile("data"))

testServer(server, {
  session$setInputs(method = "resistant", sens = 4.5, penalty = 10, cycle = "auto")
  check("nothing is analyzed before data arrives", is.null(full_result()))

  session$setInputs(sample = "server")
  res <- full_result()
  check("a sample loads and is analyzed", !is.null(res) && res$meta$n == 1008)
  check("the sample brings its known events", nrow(rv$known) == 1)
  check("the known event labels the level shift", any(res$events$known == "Two servers added"))
  session$setInputs(sample = "../../etc/passwd")
  check("an unknown sample name is ignored", rv$source$sample == "server")

  # Settings the controls cannot produce are held to their ranges.
  session$setInputs(sens = -5)
  check("a negative sensitivity is held to the lowest setting", settings()$sens == 2)
  session$setInputs(sens = "Inf", method = "drop table", cycle = "<script>")
  check("nonsense settings fall back", settings()$sens == 4.5 && settings()$method == "resistant" && settings()$cycle == "auto")
  session$setInputs(sens = 4.5)

  # Decisions
  id <- full_result()$events$id[1]
  session$setInputs(decision = list(id = id, status = "confirmed", note = "real"))
  check("a decision is kept", rv$decisions[[id]]$status == "confirmed")
  session$setInputs(decision = list(id = "../../x", status = "confirmed", note = "x"))
  session$setInputs(decision = list(id = id, status = "owned", note = "x"))
  check("a malformed id or status is ignored", length(rv$decisions) == 1 && rv$decisions[[id]]$status == "confirmed")
  session$setInputs(decision = list(id = id, status = "confirmed", note = strrep("a", 9000)))
  check("a note is cut to four thousand characters", nchar(rv$decisions[[id]]$note) == 4000)
  session$setInputs(decision = list(id = id, status = "new", note = ""))
  check("clearing a decision forgets it", is.null(rv$decisions[[id]]))
  session$setInputs(decision = list(id = id, status = "dismissed", note = "noise"))

  # Known events
  session$setInputs(known_label = "Holiday", known_start = "2026-05-25 14:00", known_end = "", known_ok = 1)
  check("a known event can be added", nrow(rv$known) == 2)
  check("a new known event labels the outage it overlaps", any(full_result()$events$known == "Holiday"))
  session$setInputs(known_label = "", known_start = "garbage", known_ok = 2)
  check("a known event without a label or time is refused", nrow(rv$known) == 2)
  session$setInputs(known_remove = list(index = 99))
  check("removing a known event that is not there changes nothing", nrow(rv$known) == 2)
  session$setInputs(known_remove = list(index = 2))
  check("a known event can be removed", nrow(rv$known) == 1)

  # Exports
  for (name in c("dl_report", "dl_events", "dl_series", "dl_script", "dl_review")) {
    path <- output[[name]]
    check(paste("the", name, "export writes a file"), file.exists(path) && file.size(path) > 100)
  }
  ev_csv <- utils::read.csv(output$dl_events, stringsAsFactors = FALSE)
  check("the events CSV carries the decision and note", any(ev_csv$decision == "Dismissed" & ev_csv$note == "noise"))
  report <- paste(readLines(output$dl_report, warn = FALSE), collapse = "\n")
  check("the report lists the decision", grepl("Dismissed", report) && grepl("<svg", report, fixed = TRUE))

  # A saved review reopened in a fresh state brings everything back.
  saved <- output$dl_review
  rv$decisions <- list(); rv$known <- empty_known()
  session$setInputs(review_file = list(datapath = saved, name = "review.json"))
  check("a saved review restores its decisions", rv$decisions[[id]]$status == "dismissed")
  check("a saved review restores its known events", nrow(rv$known) == 1)

  # A file of one's own
  csv <- tempfile(fileext = ".csv")
  utils::write.csv(data.frame(when = format(sample_sensor()$stamp, "%Y-%m-%d %H:%M"), temp = sample_sensor()$value), csv, row.names = FALSE)
  session$setInputs(file = list(datapath = csv, name = "room.csv"))
  check("an uploaded file is read and its columns guessed", rv$guess$time_pick == "when" && rv$guess$value_pick == "temp")
  session$setInputs(col_time = "when", col_value = "temp", col_split = "", dup_rule = "first", use_columns = 1)
  check("the chosen columns start a review", rv$source$name == "room.csv" && full_result()$meta$n == nrow(sample_sensor()))
  check("a new file starts with no decisions", length(rv$decisions) == 0)
  rds <- tempfile(fileext = ".rds"); saveRDS(1, rds)
  session$setInputs(file = list(datapath = rds, name = "x.rds"))
  check("an R data file is refused and the review is untouched", rv$source$name == "room.csv")

  # The model is asked only when one is ready, and never about a bad id.
  session$setInputs(ask_event = list(id = "ev-spike-../../x"))
  check("a malformed event id never reaches the model", length(rv$model_notes) == 0)
})

# Machine level actions are refused to a visitor reached over a network.
remote <- list(REMOTE_ADDR = "203.0.113.9")
check("a session from another machine is not local", !client_is_local(remote))
check("a session behind a proxy is not local", !client_is_local(list(REMOTE_ADDR = "127.0.0.1", HTTP_X_FORWARDED_FOR = "203.0.113.9")))
check("a session from this machine is local", client_is_local(list(REMOTE_ADDR = "127.0.0.1")))
check("a file address is never a model address", !valid_model_address("file:///etc/passwd"))
check("a model name cannot carry a second command", !valid_model_name("llama3.2; rm -rf ~"))

cat(sprintf("\nServer: %d passed, %d failed\n", ok, bad))
if (bad > 0) quit(status = 1)
