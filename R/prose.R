# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# prose.R
# Plain sentences built from the numbers alone, so the app reads the same
# with or without a local model. Every sentence a reviewer sees about an
# event, the run, the data, or the agreement check is assembled here, which
# also lets the writing standards be checked against every sentence the app
# can produce rather than only the ones in the source.

fmt_stamp <- function(x, cadence) {
  step <- cadence$step
  if (!is.finite(step) || step < 86400) format(x, "%b %d, %Y %H:%M", tz = "UTC")
  else format(x, "%b %d, %Y", tz = "UTC")
}

fmt_num <- function(x) {
  if (length(x) != 1 || !is.finite(x)) return("?")
  # Format "f" with no decimals rather than "d", which casts to a 32 bit
  # integer and turns byte counts past 2.1 billion into NA. Past a trillion,
  # digit groups stop being readable and scientific notation says more.
  out <- if (abs(x) >= 1e12) formatC(x, format = "g", digits = 4)
  else if (abs(x) >= 1000) formatC(x, format = "f", digits = 0, big.mark = ",")
  else formatC(x, format = "g", digits = 4)
  trimws(out)
}

# Multiples of the usual variation keep one decimal while they are small
# enough to read and switch to grouped digits once a decimal adds nothing.
fmt_mult <- function(x) {
  if (length(x) != 1 || !is.finite(x)) return("?")
  if (x >= 1000) fmt_num(x) else sprintf("%.1f", x)
}

# A length of time in the largest unit that keeps it a whole or near whole
# number, such as 6 hours or 2.5 days.
fmt_duration <- function(seconds) {
  units <- c(year = 365.2425 * 86400, month = MONTH_SECONDS, week = 604800, day = 86400,
             hour = 3600, minute = 60, second = 1)
  for (u in names(units)) {
    v <- seconds / units[[u]]
    if (v >= 1) {
      v <- round(v, if (v < 10) 1 else 0)
      return(sprintf("%s %s%s", format(v, big.mark = ","), u, if (v == 1) "" else "s"))
    }
  }
  "under a second"
}

plural <- function(n, one, many = paste0(one, "s")) {
  sprintf("%s %s", formatC(n, big.mark = ",", format = "d"), if (n == 1) one else many)
}

listing <- function(bits) {
  if (length(bits) <= 1) return(paste(bits, collapse = ""))
  if (length(bits) == 2) return(paste(bits, collapse = " and "))
  paste0(paste(bits[-length(bits)], collapse = ", "), ", and ", bits[length(bits)])
}

# The plain names of the four kinds of event, used in sentences and lists.
EVENT_WORDS <- c(spike = "spike", dip = "dip", run = "sustained stretch", shift = "level shift")

# A title says the kind of event and, for stretches and shifts, which way.
event_title <- function(type, direction) {
  vapply(seq_along(type), function(i) switch(type[i],
    spike = "Spike", dip = "Dip",
    run = if (direction[i] == "above") "Sustained high stretch" else "Sustained low stretch",
    shift = if (direction[i] == "above") "Level shift up" else "Level shift down",
    "Event"), character(1))
}

# One sentence or two per event, from its numbers alone. Each kind gets the
# reading a reviewer most needs: a single reading against what was
# expected, a stretch by its length, a step by the levels either side.
event_prose <- function(ev, series, meta) {
  cad <- meta$cadence
  at <- fmt_stamp(series$stamp[ev$peak], cad)
  obs <- series$value[ev$peak]
  exp <- series$expected[ev$peak]
  mult <- fmt_mult(ev$size)
  if (ev$type %in% c("spike", "dip")) {
    sprintf(paste0("At %s the reading was %s where about %s was expected, %s times the usual ",
                   "variation %s it. A single reading this far out usually traces to one ",
                   "discrete cause, or to a faulty reading."),
            at, fmt_num(obs), fmt_num(exp), mult, if (ev$type == "spike") "above" else "below")
  } else if (ev$type == "run") {
    sprintf(paste0("From %s to %s the series stayed %s its expected range for %s in a row, ",
                   "reaching %s times the usual variation. A stretch this long points to a ",
                   "condition that lasted rather than a single blip."),
            fmt_stamp(series$stamp[ev$start], cad), fmt_stamp(series$stamp[ev$end], cad),
            ev$direction, plural(ev$len, "reading"), mult)
  } else {
    sprintf(paste0("Around %s the usual level moved from about %s to about %s and stayed ",
                   "there, a change of %s times the usual variation. A step that holds ",
                   "usually means something structural changed, such as a deploy, a price ",
                   "change, or new hardware."),
            at, fmt_num(ev$before_level), fmt_num(ev$after_level), mult)
  }
}

# The run in a sentence: how much data, how often, over what span, how much
# of the movement the rhythm explains, and what stands out.
overall_prose <- function(res, chance = NULL) {
  m <- res$meta; ev <- res$events
  span <- sprintf("from %s to %s", fmt_stamp(m$from, m$cadence), fmt_stamp(m$to, m$cadence))
  lead <- sprintf("%s taken %s, %s.", plural(m$n, "reading"), m$cadence$every, span)
  season <- if (length(m$periods) && m$season_share >= 0.05) {
    sprintf(" A %s rhythm explains about %d percent of the movement.",
            listing(CYCLE_NAMES[m$cycles]), round(m$season_share * 100))
  } else ""
  if (nrow(ev) == 0) {
    return(paste0(lead, season, " Nothing crossed the line at the current sensitivity. ",
                  "Lowering it looks closer."))
  }
  counts <- table(factor(ev$type, levels = names(EVENT_WORDS)))
  counts <- counts[counts > 0]
  bits <- vapply(names(counts), function(t) {
    n <- counts[[t]]
    if (n == 1) paste("1", EVENT_WORDS[[t]]) else paste(n, if (t == "run") "sustained stretches" else paste0(EVENT_WORDS[[t]], "s"))
  }, character(1))
  paste0(lead, season, " ", toupper(substr(listing(bits), 1, 1)), substr(listing(bits), 2, 1e4),
         if (sum(counts) == 1) " stands" else " stand", " out.")
}

# The chance check in words, rounded to whole readings, because a fraction
# of a reading means nothing to a reviewer.
chance_prose <- function(chance, n) {
  if (is.null(chance) || !is.finite(chance$mean)) return(NULL)
  amount <- if (chance$mean < 0.05) "no readings"
            else if (chance$mean < 1) "less than one reading"
            else sprintf("about %s", plural(round(chance$mean), "reading"))
  sprintf(paste0("Chance check: on %s of this length and rhythm with no events in ",
                 "them, this setting flagged %s %s."),
          if (chance$reps == 1) "a quiet rehearsal series" else sprintf("%d quiet rehearsal series", chance$reps),
          amount, if (chance$reps == 1) "" else "on average")
}

# The agreement check in a sentence, for the event in focus and the report.
agreement_prose <- function(e, meta) {
  seen <- strsplit(e$seen_by, "|", fixed = TRUE)[[1]]
  methods <- if (e$seen_n == e$seen_of) {
    sprintf("All %d methods that could run see it.", e$seen_of)
  } else if (e$seen_n == 1) {
    sprintf("Only %s sees it.", seen[1])
  } else {
    sprintf("%d of %d methods see it: %s.", e$seen_n, e$seen_of, listing(seen))
  }
  margin <- if (e$type == "shift") {
    sprintf(" The step is %s times the smallest step the app reports.", fmt_mult(e$margin))
  } else {
    sprintf(" It sits %s times as far out as the line.", fmt_mult(e$margin))
  }
  holds <- if (e$type == "shift") {
    if (isTRUE(e$holds)) " It still stands when twice the proof is demanded."
    else " It does not survive when twice the proof is demanded."
  } else ""
  paste0(methods, margin, holds)
}

RATING_WORDS <- c(strong = "Strong", moderate = "Moderate", weak = "Weak")

# The data check, one short line per fact worth knowing before the events.
data_check_lines <- function(check, meta) {
  out <- character(0)
  if (!is.null(check)) {
    left <- check$bad_time + check$bad_value
    if (left > 0) {
      out <- c(out, sprintf("%s left out: %s.", plural(left, "row"), listing(c(
        if (check$bad_time > 0) sprintf("%s with no readable time", format(check$bad_time, big.mark = ",")),
        if (check$bad_value > 0) sprintf("%s with no number", format(check$bad_value, big.mark = ","))))))
    }
    if (check$shared > 0) {
      rule <- switch(check$duplicates, mean = "averaged", sum = "added together", "kept the first")
      out <- c(out, sprintf("%s shared a time with another row and were %s.",
                            plural(check$shared, "reading"),
                            if (check$duplicates == "first") "dropped, keeping the first" else rule))
    }
    if (isTRUE(check$ambiguous)) {
      out <- c(out, sprintf("Dates were read %s. Every date in the file reads either way, so check that this matches how the file was written.",
                            if (check$time_how == "month_first") "month first" else "day first"))
    }
    if (!is.na(check$split_col)) {
      out <- c(out, sprintf("Only rows where %s is %s are in this series.", check$split_col, check$split_value))
    }
  }
  if (!isTRUE(meta$cadence$regular)) {
    out <- c(out, "Readings are not on a regular step, so no rhythm was removed and gaps cannot be counted.")
  } else if (meta$missing > 0) {
    out <- c(out, sprintf("%s missing on the %s grid. The longest gap is %s, after %s.",
                          plural(meta$missing, "reading is", "readings are"), meta$cadence$label,
                          fmt_duration(meta$longest_gap * meta$cadence$step),
                          fmt_stamp(meta$longest_gap_after, meta$cadence)))
  }
  if (meta$merged > 0) {
    out <- c(out, sprintf("%s fell on the same step as an earlier one and %s left out.",
                          plural(meta$merged, "reading"), if (meta$merged == 1) "was" else "were"))
  }
  out <- c(out, meta$cycle_notes, meta$fallback)
  if (!length(out)) out <- "Every row was read, and no readings are missing."
  out
}
