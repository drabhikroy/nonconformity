# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# help.R
# The Help dialog: everything a reader might need to look up, in short
# sections opened one at a time, grouped by the situation they are in.
#
# Help that arrives as one long page is help nobody reads, because finding the
# paragraph that matters costs more than guessing. Each section is a question
# a person would actually ask, closed until asked for, and where the answer is
# about parts of the screen a Show me button walks through them in place.

help_section <- function(question, ..., open = FALSE, show = NULL) {
  tags$details(class = "help-section", open = if (open) NA else NULL,
    tags$summary(question),
    div(class = "help-body", ..., if (length(show)) show_me_button(show)))
}

help_term <- function(term, meaning) {
  div(class = "help-term", tags$span(class = "term-name", term),
      tags$span(class = "term-meaning", meaning))
}

help_groups <- function() {
  list(
    "Getting started" = tagList(
      help_section("What does this app do", open = TRUE,
        tags$p("It learns the usual level and rhythm of a series of readings, such as server load, sales, or a sensor, and points to the moments that break that pattern. Then it walks you through each one until the review is done, and hands you a report."),
        show = c("ways", "samples", "file", "resume")),
      help_section("How does a review go",
        tags$p("Load a series, look over the queue of events, and take them one at a time. For each, read what happened and how well the checks agree, then confirm it, mark it as expected, or dismiss it, with a note if you like. When every event has a decision, take the report."),
        show = c("source", "queue", "chart", "focus", "decide", "note", "export")),
      help_section("Which keys can I use",
        help_term("J or the down arrow", "The next event in the queue."),
        help_term("K or the up arrow", "The previous event."),
        help_term("C", "Confirm the event in focus as a real problem."),
        help_term("E", "Mark it as expected."),
        help_term("D", "Dismiss it as a false alarm."),
        help_term("N", "Jump to its note."),
        help_term("Tab and arrows", "On the chart, Tab reaches the markers and the arrow keys move between them."))),

    "Your data" = tagList(
      help_section("Which files can I bring",
        tags$p(sprintf("CSV, tab separated text, Excel (.xlsx and .xls), SPSS (.sav), and Stata (.dta), up to %d MB and %s readings. R data files are refused, because they can carry code that runs when opened.",
                       MAX_UPLOAD_MB, format(MAX_READINGS, big.mark = ","))),
        show = c("file")),
      help_section("What shape should the data be in",
        tags$p("One column of times and one column of numbers, one reading per row. Other columns are fine and are ignored. A file holding several series, such as one per host, works too: choose the column that names the series, then pick one."),
        tags$p("Times can be ISO dates and times, dates written with slashes, or seconds since 1970. They are read as written, so a file kept in local time keeps its own clock.")),
      help_section("What happens to rows that do not fit",
        tags$p("Rows with no readable time or no number are left out and counted in the data check. Readings that share a time are kept first, averaged, or added, as you choose; adding suits counts logged one row per occurrence. Missing readings are counted too, and the chart breaks its line across them rather than drawing straight through.")),
      help_section("Does my data leave this computer",
        tags$p("No. Every number is computed here. The optional local model, if you set one up, receives the analysis and your notes, never the readings, and it runs on this machine too."))),

    "How events are found" = tagList(
      help_section("What counts as an event",
        tags$p("Each reading is compared with its expected level, built from the trend and any rhythm, and judged by how many multiples of the usual variation it sits away. Past the line set by Sensitivity, it is flagged. One or two readings in a row make a spike or a dip, three or more on the same side make a sustained stretch, and a lasting change of level is found separately as a shift."),
        show = c("chart", "detect")),
      help_section("Which method should I use",
        help_term("Resistant seasonal", "The default. Running medians learn the level and the rhythm, so the outliers being looked for cannot drag the baseline toward them, and lasting level changes are found by binary segmentation."),
        help_term("Rolling z-score", "Compares each reading with the readings just before it. Quick to react and blind to rhythm, so on rhythmic data it flags the rhythm itself."),
        help_term("Seasonal decomposition", "Fits each rhythm by loess (STL, extended to several rhythms as MSTL). Needs readings on a regular step and two full turns of a rhythm, and hands the run to the default method when either is missing.")),
      help_section("What does the rhythm setting do",
        tags$p("Auto removes the rhythms that suit the step between readings: a daily and a weekly rhythm for data taken every few minutes or hours, a weekly one for daily data, a yearly one for monthly data. A rhythm is removed only when the series covers four full turns of it, and the data check says when one was skipped and why.")),
      help_section("What does the chance check mean",
        tags$p("It rehearses the method on series built to match yours in length, gaps, rhythm, and usual variation, with no events in them, and counts what gets flagged. That count is how many of your flags could be chance at this setting. It answers the question a significance level is usually asked to answer, in readings rather than in a probability, and it measures the method as built rather than as a formula promises."),
        show = c("detect"))),

    "Reviewing events" = tagList(
      help_section("What is the agreement check",
        tags$p("One method crossing one line is a single check. The agreement check asks more of every event: do the other methods also see something at that moment, and how far past the line does it sit. A level change is also asked whether it holds when twice the proof is demanded."),
        help_term("Strong", "Several methods see it and it sits well past the line, or a level change holds under the stricter test and is clearly large."),
        help_term("Moderate", "One of those holds and the other is borderline."),
        help_term("Weak", "Only the chosen method sees it and it barely crosses the line. Often worth a quick look and a dismissal."),
        tags$p("The rolling z-score method ignores rhythm, so on rhythmic data it stays quiet where the others speak, and two of three is common for a real event."),
        show = c("agreement")),
      help_section("What do the three decisions mean",
        help_term("Confirmed", "A real problem or change worth acting on or reporting."),
        help_term("Expected", "Real, but known and planned, such as a deploy or a holiday."),
        help_term("Dismissed", "A false alarm, such as a faulty reading or noise near the line."),
        tags$p("Decisions belong to the event, not the setting, so changing the sensitivity keeps the decision on any event it finds again."),
        show = c("decide", "note")),
      help_section("How do known events work",
        tags$p("Add things you already know happened, one at a time or from a CSV with a time column, an optional end column, and a label column. An event that lines up with one, with a step of slack either side, carries its label, and the chart marks each known event with a flag along the top."),
        show = c("known"))),

    "Keeping your work" = tagList(
      help_section("What can I take with me",
        help_term("Report", "A single page that opens in any browser and prints well: the chart, every event with its decision and note, the settings, the data check, and the chance check."),
        help_term("Events", "A CSV with one row per event, ready for a spreadsheet or a ticket."),
        help_term("Clean series", "The readings exactly as analyzed, one time and one value per row."),
        help_term("R script", "Reruns the analysis on the clean series in plain R, with the detection code inside it and nothing to install."),
        help_term("Saved review", "Your decisions, notes, known events, and settings, to open later from the Start screen."),
        tags$p("The chart saves on its own as an SVG for editing or a PNG for a slide."),
        show = c("export")),
      help_section("Does a saved review hold my data",
        tags$p("No. It holds the decisions and settings and a fingerprint of the series. When you open it, the app asks for the same file again, and says so if the file it meets is not the one the review was written about. A review of a sample reopens the sample by itself."))),

    "Local model" = tagList(
      help_section("What does the local model do",
        tags$p("It is optional. It can suggest likely causes for the event in focus, summarize the review, draft an incident note, and answer questions about the analysis. It receives the analysis, your decisions, and your notes, never the readings, and everything it writes is labeled with its name and kept apart from the computed text."),
        show = c("models")),
      help_section("How do I set one up",
        tags$p("Open Local model in the header. It walks through three steps: choose whether to use Ollama installed on this computer or let the app download it into its own folder, start it, and pick a model. The app can check this computer first, with your permission, to suggest which models will run well."))),

    "About" = tagList(
      tags$dl(class = "about-grid",
        tags$dt("Version"), tags$dd(paste(APP_NAME, APP_VERSION)),
        tags$dt("Latest"), tags$dd(tags$a(href = APP_LATEST, target = "_blank", rel = "noopener",
                                          "The most recent release on GitHub")),
        tags$dt("License"), tags$dd(tags$a(href = "https://polyformproject.org/licenses/noncommercial/1.0.0",
                                           target = "_blank", rel = "noopener",
                                           "PolyForm Noncommercial License 1.0.0"),
                                    ". Personal, academic, nonprofit, and government use are permitted."),
        tags$dt("Copyright"), tags$dd("Copyright 2026 Abhik Roy."),
        tags$dt("Fonts"), tags$dd("Inter, Fraunces, and IBM Plex Mono, under the SIL Open Font License 1.1.")),
      help_section("Sources",
        tags$p("Bandara, K., Hyndman, R. J., and Bergmeir, C. (2025). MSTL: A seasonal-trend decomposition algorithm for time series with multiple seasonal patterns. International Journal of Operational Research, 52, 79 to 98."),
        tags$p("Cleveland, R. B., Cleveland, W. S., McRae, J. E., and Terpenning, I. (1990). STL: A seasonal-trend decomposition procedure based on loess. Journal of Official Statistics, 6, 3 to 73."),
        tags$p("Hampel, F. R. (1974). The influence curve and its role in robust estimation. Journal of the American Statistical Association, 69, 383 to 393."),
        tags$p("Killick, R., Fearnhead, P., and Eckley, I. A. (2012). Optimal detection of changepoints with a linear computational cost. Journal of the American Statistical Association, 107, 1590 to 1598."),
        tags$p("Leys, C., Ley, C., Klein, O., Bernard, P., and Licata, L. (2013). Detecting outliers: Do not use standard deviation around the mean, use absolute deviation around the median. Journal of Experimental Social Psychology, 49, 764 to 766."),
        tags$p("Rousseeuw, P. J., and Croux, C. (1993). Alternatives to the median absolute deviation. Journal of the American Statistical Association, 88, 1273 to 1283."),
        tags$p("Scott, A. J., and Knott, M. (1974). A cluster analysis method for grouping means in the analysis of variance. Biometrics, 30, 507 to 512."),
        tags$p("Tukey, J. W. (1977). Exploratory Data Analysis. Addison-Wesley."),
        tags$p("Wasserstein, R. L., and Lazar, N. A. (2016). The ASA statement on p values. The American Statistician, 70, 129 to 133.")))
  )
}

help_body <- function() {
  groups <- help_groups()
  ids <- paste0("help-g", seq_along(groups))
  tagList(
    div(class = "help-top",
      tags$p(class = "help-lede", "Pick a group, then the question that matches what you are trying to do."),
      tags$button(type = "button", class = "btn", onclick = "Nonconformity.openTourFromHelp()",
                  "Take the short tour")),
    div(class = "help-layout",
      div(class = "help-groups", role = "tablist", `aria-orientation` = "vertical",
        lapply(seq_along(groups), function(i) {
          tags$button(type = "button", class = "help-group-btn", role = "tab",
            id = paste0(ids[i], "-tab"), `aria-controls` = ids[i],
            `aria-selected` = if (i == 1) "true" else "false",
            onclick = sprintf("Nonconformity.helpGroup('%s')", ids[i]),
            names(groups)[i])
        })),
      div(lapply(seq_along(groups), function(i) {
        div(id = ids[i], class = paste("help-panel", if (i == 1) "is-on"),
            role = "tabpanel", `aria-labelledby` = paste0(ids[i], "-tab"),
            groups[[i]])
      }))))
}
