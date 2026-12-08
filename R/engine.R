# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# engine.R
# Detection. Everything that turns a series of timestamped readings into a
# list of events lives here, in base R and the stats package only, so the
# exported script can carry this file word for word and rerun an analysis
# with nothing else installed.
#
# A resistant baseline learns the usual level and rhythm, the usual
# variation around it is measured with the median absolute deviation, and a
# reading is judged by how many multiples of that variation it sits away.
# Three methods build the baseline differently and share one event format.

# Cadence ----
# The cadence is the usual step between readings. It places every reading on
# a regular grid, so a missing reading leaves a hole rather than shifting
# every later reading one slot along the cycle.

MONTH_SECONDS <- 365.2425 / 12 * 86400

cadence_words <- function(n, unit) {
  if (n == 1) return(list(every = paste("every", unit), one = unit))
  list(every = sprintf("every %s %ss", format(n, big.mark = ","), unit),
       one = sprintf("%s %s", format(n, big.mark = ","), unit))
}

infer_cadence <- function(stamps) {
  secs <- sort(as.numeric(stamps))
  gaps <- diff(secs)
  gaps <- gaps[gaps > 0]
  irregular <- list(step = NA_real_, unit = "none", months = NA_real_,
                    regular = FALSE, label = "irregular",
                    every = "at irregular times", one = "irregular step")
  if (length(gaps) == 0) return(irregular)
  step <- stats::median(gaps)

  # Calendar months vary from 28 to 31 days, so monthly, quarterly, and
  # yearly data are counted in months rather than in seconds.
  unit <- "seconds"; months <- NA_real_
  for (m in c(1, 3, 12)) {
    if (abs(step / (m * MONTH_SECONDS) - 1) < 0.08) {
      unit <- "months"; months <- m; step <- m * MONTH_SECONDS
    }
  }
  # A series is regular when nearly every gap is a whole number of steps.
  # A gap of three steps is a regular series with two readings missing; a
  # gap of two and a half steps means the clock itself wanders.
  ratio <- gaps / step
  whole <- abs(ratio - round(ratio)) <= 0.1 & round(ratio) >= 1
  if (mean(whole) < 0.8) return(c(irregular, list(step = step)))

  words <- if (unit == "months") {
    switch(as.character(months),
      "1" = list(label = "monthly", every = "every month", one = "month"),
      "3" = list(label = "quarterly", every = "every quarter", one = "quarter"),
      list(label = "yearly", every = "every year", one = "year"))
  } else {
    near <- function(x) abs(x - round(x)) < 0.01 * max(1, x)
    if (step >= 86400 && near(step / 86400)) {
      d <- round(step / 86400)
      if (d == 7) list(label = "weekly", every = "every week", one = "week")
      else c(list(label = if (d == 1) "daily" else paste(d, "day")), cadence_words(d, "day"))
    } else if (step >= 3600 && near(step / 3600)) {
      h <- round(step / 3600)
      c(list(label = if (h == 1) "hourly" else paste(h, "hour")), cadence_words(h, "hour"))
    } else if (step >= 60 && near(step / 60)) {
      m <- round(step / 60)
      c(list(label = paste(m, "minute")), cadence_words(m, "minute"))
    } else {
      s <- round(step)
      c(list(label = paste(s, "second")), cadence_words(s, "second"))
    }
  }
  c(list(step = step, unit = unit, months = months, regular = TRUE), words)
}

# The slot each reading occupies on the regular grid, counting from zero.
# Monthly data count calendar months, so February is one slot like any other.
grid_index <- function(stamps, cad) {
  if (!isTRUE(cad$regular)) return(seq_along(stamps) - 1L)
  if (cad$unit == "months") {
    lt <- as.POSIXlt(stamps, tz = "UTC")
    month_no <- lt$year * 12 + lt$mon
    return(as.integer(round((month_no - month_no[1]) / cad$months)))
  }
  as.integer(round((as.numeric(stamps) - as.numeric(stamps[1])) / cad$step))
}

# Cycles ----
# A cycle is a rhythm in calendar time. Its length in readings follows from
# the cadence: a day is 24 hourly readings or 288 taken every five minutes.
# It is used only where the series covers four turns of it.

CYCLE_SECONDS <- c(hour = 3600, day = 86400, week = 604800,
                   year = 365.2425 * 86400)
CYCLE_NAMES <- c(hour = "hourly", day = "daily", week = "weekly", year = "yearly")

CYCLE_CHOICES <- c("Auto" = "auto", "None" = "none", "Daily" = "day",
                   "Weekly" = "week", "Daily and weekly" = "dayweek",
                   "Yearly" = "year", "Hourly" = "hour")

cycle_length <- function(cad, cycle) {
  if (!isTRUE(cad$regular)) return(NA_integer_)
  p <- if (cad$unit == "months") {
    if (cycle == "year") 12 / cad$months else NA_real_
  } else {
    CYCLE_SECONDS[[cycle]] / cad$step
  }
  # A cycle must land on a whole number of readings. A year is the one
  # exception, since neither weeks nor days divide it evenly: a yearly cycle
  # of weekly data is taken as 52 weeks and of daily data as 365 days, and
  # allowed to drift by about a day a year.
  slack <- if (cycle == "year") 0.3 else 0.02
  if (!is.finite(p) || p < 3 || abs(p - round(p)) > slack) return(NA_integer_)
  as.integer(round(p))
}

auto_cycles <- function(cad) {
  if (!isTRUE(cad$regular)) return(character(0))
  if (cad$unit == "months") return("year")
  if (cad$step < 86400) return(c("day", "week"))
  if (cad$step < 7 * 86400) return(c("week", "year"))
  "year"
}

choose_periods <- function(cad, choice, slots) {
  wanted <- switch(choice %||% "auto",
    auto = auto_cycles(cad), none = character(0), dayweek = c("day", "week"),
    hour = "hour", day = "day", week = "week", year = "year",
    auto_cycles(cad))
  periods <- integer(0); used <- character(0); notes <- character(0)
  span_word <- function(cycle, cover) sprintf("%.1f", cover)
  for (cycle in wanted) {
    p <- cycle_length(cad, cycle)
    if (is.na(p)) {
      # Auto quietly skips what does not fit; an explicit choice is told why.
      if (choice != "auto") {
        notes <- c(notes, sprintf("A %s cycle does not fit readings taken %s, so none was removed.",
                                  CYCLE_NAMES[[cycle]], cad$every))
      }
      next
    }
    cover <- slots / p
    if (cover < 4) {
      if (choice != "auto" || cover >= 2) {
        notes <- c(notes, sprintf(
          "A %s cycle needs four full repeats before its shape can be trusted. This series covers %s, so none was removed.",
          CYCLE_NAMES[[cycle]], span_word(cycle, cover)))
      }
      next
    }
    periods <- c(periods, p); used <- c(used, cycle)
  }
  ord <- order(periods)
  list(periods = periods[ord], cycles = used[ord], notes = notes)
}

# Decomposition ----
# A running median gives the trend because a median shrugs off the very
# outliers the app is looking for, where a mean smoother bends toward them.
# Seasonal terms are per position medians of the detrended values, with the
# position read from the grid so gaps do not knock the rhythm out of phase.

decompose_series <- function(value, k, periods) {
  n <- length(value)
  slots <- max(k) + 1L
  density <- n / slots
  base_p <- if (length(periods)) max(periods) else 0L
  # The window spans whole cycles, four where the data allow, because a
  # running median absorbs any excursion longer than half its window. With
  # no cycle, the width follows the length of the series.
  cap <- max(7L, floor(n / 3))
  if (base_p == 0L) {
    win <- min(max(25L, n %/% 20L), cap)
  } else {
    pr <- max(3L, as.integer(round(base_p * density)))
    win <- 4L * pr + 1L
    if (win > cap) win <- 2L * pr + 1L
    if (win > cap) win <- pr + 1L
    if (win > cap) win <- cap
  }
  win <- as.integer(max(7L, min(win, n - (n %% 2 == 0))))
  if (win %% 2L == 0L) win <- win - 1L
  trend <- as.numeric(stats::runmed(value, win, endrule = "median"))
  seasonal <- rep(0, n)
  # Cycles come off one at a time, shortest first. Hourly operations often
  # carry a daily rhythm with a weekly one on top, and removing only the
  # daily one leaves weekend steps that pass for level shifts.
  for (p in periods) {
    pos <- k %% p
    med <- tapply(value - trend - seasonal, factor(pos, levels = 0:(p - 1L)), stats::median)
    shape <- smooth_cycle(as.numeric(med), n / p)
    layer <- shape[pos + 1L]
    seasonal <- seasonal + (layer - stats::median(layer))
  }
  # A second trend pass runs with the rhythm removed. Near the ends the
  # running median echoes the raw value, which still holds the cycle and
  # would otherwise be subtracted twice.
  if (length(periods)) {
    trend <- as.numeric(stats::runmed(value - seasonal, win, endrule = "median"))
  }
  list(trend = trend, seasonal = seasonal,
       remainder = value - trend - seasonal, window = win)
}

# A per position median from only a handful of repeats partly memorizes
# their noise, which shrinks the measured variation and lets ordinary
# readings pass for events. Averaging each position with its neighbors on
# the cycle, wrapping around, until about 25 readings stand behind every
# value keeps that shrinkage near four percent. A daily shape from six weeks
# of hourly data has 42 readings per position and is left as it is.
smooth_cycle <- function(shape, per_position) {
  p <- length(shape)
  q <- ceiling(25 / max(1, per_position))
  q <- min(q, max(1L, p %/% 8L))
  if (q %% 2 == 0) q <- q + 1
  if (is.na(q) || q <= 1) {
    if (anyNA(shape)) shape[is.na(shape)] <- stats::median(shape, na.rm = TRUE)
    return(shape)
  }
  half <- (q - 1) %/% 2
  vapply(seq_len(p), function(i) {
    around <- ((i - 1L + (-half:half)) %% p) + 1L
    mean(shape[around], na.rm = TRUE)
  }, numeric(1))
}

# A resistant spread (Rousseeuw and Croux, 1993), with fallbacks so a
# constant stretch never divides by zero.
resistant_scale <- function(x, fallback = 1) {
  s <- stats::mad(x)
  if (!is.finite(s) || s == 0) s <- stats::sd(x)
  if (!is.finite(s) || s == 0) s <- fallback
  s
}

build_expected <- function(df, k, cad, period_choice = "auto") {
  cyc <- choose_periods(cad, period_choice, max(k) + 1L)
  parts <- decompose_series(df$value, k, cyc$periods)
  list(cad = cad, k = k, periods = cyc$periods, cycles = cyc$cycles,
       cycle_notes = cyc$notes, parts = parts, n = nrow(df),
       scale = resistant_scale(parts$remainder))
}

# Point events ----
# Scores are in multiples of the threshold, so a reading is flagged at an
# absolute score of one. Neighboring flagged readings on the same side of
# the baseline join into one event: one or two readings make a spike or a
# dip, and three or more make a sustained stretch. Readings that swing from
# one side to the other stay separate events, since an oscillation is not a
# stretch above or below anything.

empty_events <- function() {
  data.frame(start = integer(0), end = integer(0), peak = integer(0),
             peak_score = numeric(0), mean_score = numeric(0), len = integer(0),
             type = character(0), direction = character(0),
             before_level = numeric(0), after_level = numeric(0),
             stringsAsFactors = FALSE)
}

find_point_events <- function(score, min_run = 3L) {
  side <- ifelse(is.finite(score) & abs(score) >= 1, sign(score), 0)
  if (!any(side != 0)) return(empty_events())
  r <- rle(side)
  ends <- cumsum(r$lengths)
  starts <- ends - r$lengths + 1L
  keep <- which(r$values != 0)
  rows <- lapply(keep, function(i) {
    s <- starts[i]; e <- ends[i]
    seg <- score[s:e]
    at <- which.max(abs(seg))
    data.frame(start = s, end = e, peak = s + at - 1L, peak_score = seg[at],
               mean_score = mean(seg), len = e - s + 1L, stringsAsFactors = FALSE)
  })
  ev <- do.call(rbind, rows)
  ev$type <- ifelse(ev$len >= min_run, "run", ifelse(ev$peak_score > 0, "spike", "dip"))
  ev$direction <- ifelse(ev$mean_score > 0, "above", "below")
  ev$before_level <- NA_real_
  ev$after_level <- NA_real_
  ev
}

# Level shifts ----
# Binary segmentation (Scott and Knott, 1974) on the series with its rhythm
# and drift removed. Each candidate split is the one that most reduces the
# squared error, and it is kept only when that reduction beats a penalty of
# the form c times the variance times log n, the family of penalties studied
# by Killick, Fearnhead, and Eckley (2012). The Shift caution setting is c,
# so the control moves in the same units as the noise.

find_shifts <- function(x, scale, penalty, min_len) {
  # A depth cap bounds the search, since noisy data can keep buying marginal
  # splits long after none of them describe the series.
  max_depth <- 8L
  out <- integer(0)
  threshold <- penalty * scale^2 * log(length(x))
  recurse <- function(lo, hi, depth) {
    n <- hi - lo + 1L
    if (n < 2L * min_len || depth > max_depth) return(invisible(NULL))
    cuts <- seq.int(min_len, n - min_len)
    # Running sums score every split in one pass rather than one pass per
    # split. Centering first keeps sums of large values from losing
    # precision when readings run into the billions.
    v <- x[lo:hi] - mean(x[lo:hi])
    s1 <- cumsum(v); s2 <- cumsum(v^2)
    left <- s2[cuts] - s1[cuts]^2 / cuts
    right <- (s2[n] - s2[cuts]) - (s1[n] - s1[cuts])^2 / (n - cuts)
    gains <- (s2[n] - s1[n]^2 / n) - left - right
    best <- which.max(gains)
    if (gains[best] > threshold) {
      cut_at <- lo + cuts[best] - 1L
      out <<- c(out, cut_at)
      recurse(lo, cut_at, depth + 1L)
      recurse(cut_at + 1L, hi, depth + 1L)
    }
    invisible(NULL)
  }
  if (length(x) >= 2L * min_len && scale > 0) recurse(1L, length(x), 1L)
  sort(out)
}

# Detector contract ----
# Every method takes (df, ex, sens, penalty) and returns events, expected
# (the baseline per reading), lo and hi (the band it judged against, per
# reading, so a moving threshold never leaves marks inside their own band),
# scale, and fallback, a sentence when it could not run as itself.

# Method: resistant seasonal ----
# The default. Medians resist the outliers being looked for, and binary
# segmentation finds lasting level changes.

shift_min_len <- function(ex) {
  fitted <- ex$periods[4L * ex$periods <= max(ex$k) + 1L]
  p_obs <- if (length(fitted)) round(min(fitted) * ex$n / (max(ex$k) + 1L)) else 0
  max(5L, as.integer(p_obs))
}

detect_resistant <- function(df, ex, sens, penalty) {
  parts <- ex$parts; n <- ex$n; scale <- ex$scale
  deseason <- df$value - parts$seasonal
  # A shift must outlast one turn of the shortest removed cycle, or a busy
  # afternoon could pass for a new level. The longest cycle would hide any
  # change in the final week of data taken every few minutes.
  min_len <- shift_min_len(ex)

  # Segmentation assumes level plus noise, so drift comes out first. The
  # median of lagged differences gives a slope a genuine step cannot fool,
  # since few pairs straddle any one step. The lag shrinks on short series
  # rather than the estimate switching off, or a plain slope looks like a step.
  h <- min(max(min_len, floor(n / 6)), floor(n / 3))
  slope <- if (h >= 1L) stats::median(diff(deseason, lag = h)) / h else 0
  base <- deseason - slope * seq_len(n)
  # Clipping against a rolling median stops single outliers from buying cuts,
  # while a genuine step passes through.
  km <- min(min_len, n)
  if (km %% 2L == 0L) km <- km + 1L
  local_med <- if (n >= km) as.numeric(stats::runmed(base, km, endrule = "median")) else rep(stats::median(base), n)
  clipped <- pmin(pmax(base, local_med - 4 * scale), local_med + 4 * scale)
  cuts <- find_shifts(clipped, scale, penalty, min_len)

  # A cut earns an event only when it moves the level by at least two
  # multiples of the usual variation; long segments can buy a cut with
  # pooled squared error even where the local step is trivial.
  if (length(cuts) > 0) {
    strong <- vapply(cuts, function(ct) {
      lo <- max(1L, ct - 2L * min_len + 1L)
      hi <- min(n, ct + 2L * min_len)
      abs(mean(base[(ct + 1L):hi]) - mean(base[lo:ct])) >= 2 * scale
    }, logical(1))
    cuts <- cuts[strong]
  }
  # Two close cuts that step away and straight back are one excursion, not
  # two changes of regime. Dropping the pair lets the point scorer show the
  # stretch as one sustained event instead.
  if (length(cuts) >= 2) {
    drop <- rep(FALSE, length(cuts))
    bnds <- c(0L, cuts, n)
    for (j in seq_len(length(cuts) - 1L)) {
      if (cuts[j + 1L] - cuts[j] < 2L * min_len) {
        m_prev <- stats::median(base[(bnds[j] + 1L):cuts[j]])
        m_next <- stats::median(base[(cuts[j + 1L] + 1L):bnds[j + 3L]])
        if (abs(m_next - m_prev) < 2 * scale) drop[j] <- drop[j + 1L] <- TRUE
      }
    }
    cuts <- cuts[!drop]
  }

  shifts <- if (length(cuts)) do.call(rbind, lapply(cuts, function(ct) {
    lo <- max(1L, ct - 2L * min_len + 1L)
    hi <- min(n, ct + 2L * min_len)
    before <- mean(deseason[lo:ct]); after <- mean(deseason[(ct + 1L):hi])
    data.frame(start = ct, end = ct + 1L, peak = ct + 1L,
               peak_score = (after - before) / scale,
               mean_score = (after - before) / scale, len = 1L, type = "shift",
               direction = if (after > before) "above" else "below",
               before_level = before, after_level = after, stringsAsFactors = FALSE)
  })) else empty_events()

  # The trend is refit inside each segment. A running median straddling a
  # step bends toward its far side, making readings just before a drop look
  # high and just after it look low.
  bounds <- c(0L, cuts, n)
  trend <- parts$trend
  if (length(cuts)) {
    for (b in seq_len(length(bounds) - 1L)) {
      seg <- (bounds[b] + 1L):bounds[b + 1L]
      w <- min(parts$window, length(seg) - (length(seg) %% 2 == 0))
      trend[seg] <- if (w >= 3L) as.numeric(stats::runmed(deseason[seg], w, endrule = "median"))
                    else stats::median(deseason[seg])
    }
  }
  # A per segment offset then absorbs whatever level difference remains.
  step <- rep(0, n)
  for (b in seq_len(length(bounds) - 1L)) {
    seg <- (bounds[b] + 1L):bounds[b + 1L]
    step[seg] <- stats::median(df$value[seg] - parts$seasonal[seg] - trend[seg])
  }
  remainder <- df$value - trend - parts$seasonal - step
  scale2 <- resistant_scale(remainder, scale)
  points <- find_point_events(remainder / (scale2 * sens))
  # At a cut the baseline pivots, so a residual there says more about where
  # the cut landed than about the data. Points hugging a cut are dropped.
  if (nrow(points) > 0 && length(cuts) > 0) {
    near <- vapply(points$peak, function(p) any(abs(p - cuts) <= 2L), logical(1))
    points <- points[!near, , drop = FALSE]
  }
  expected <- trend + parts$seasonal + step
  list(events = rbind(points, shifts), expected = expected, scale = scale2, trend = trend + step,
       lo = expected - sens * scale2, hi = expected + sens * scale2,
       cuts = cuts, min_len = min_len, fallback = NULL)
}

# Method: rolling z-score ----
# A familiar method made resistant, in the spirit of the Hampel filter
# (Hampel, 1974): a trailing median baseline and the typical size of recent
# misses as the spread. It assumes no rhythm, so on rhythmic data it flags
# the rhythm itself, which is why it is one voice in the agreement check.

detect_rolling_z <- function(df, ex, sens, penalty) {
  n <- ex$n
  # Sixty readings is the floor for the window, since a spread from a dozen
  # readings swings enough to flag pure noise often.
  p_obs <- if (length(ex$periods)) round(max(ex$periods) * n / (max(ex$k) + 1L)) else 0
  w <- max(60L, 2L * as.integer(p_obs))
  w <- as.integer(max(5L, min(w, floor(n / 4))))
  if (w %% 2L == 0L) w <- w + 1L
  x <- df$value
  # The baseline is the median of the w readings before each one. A centered
  # running median read (w + 1) / 2 places later is exactly that trailing
  # median, computed in one pass. Trailing, since a live feed cannot borrow
  # from the future.
  warm_base <- stats::median(x[seq_len(min(w, n))])
  center <- rep(warm_base, n)
  if (n > w) {
    centered <- as.numeric(stats::runmed(x, w, endrule = "keep"))
    lag <- (w + 1L) %/% 2L
    later <- (w + 1L):n
    center[later] <- centered[later - lag]
  }
  # The spread is the median absolute miss of recent baselines, scaled to
  # match a standard deviation for normal noise, from the same window.
  miss <- abs(x - center)
  spread <- rep(1.4826 * stats::median(miss[seq_len(min(w, n))]), n)
  if (n > w) {
    centered_miss <- as.numeric(stats::runmed(miss, w, endrule = "keep"))
    spread[later] <- 1.4826 * centered_miss[later - lag]
  }
  spread[!is.finite(spread) | spread == 0] <- ex$scale
  z <- (x - center) / spread
  lo <- center - sens * spread
  hi <- center + sens * spread
  # The first window has too little history for a fair baseline, so nothing
  # there is judged, and the band widens to take in what was observed rather
  # than showing a verdict the method declined to give.
  warm <- seq_len(min(w, n))
  z[warm] <- 0
  lo[warm] <- pmin(lo[warm], x[warm])
  hi[warm] <- pmax(hi[warm], x[warm])
  list(events = find_point_events(z / sens), expected = center,
       scale = stats::median(spread), lo = lo, hi = hi, warmup = length(warm),
       fallback = NULL)
}

# Method: seasonal decomposition by loess ----
# STL (Cleveland, Cleveland, McRae, and Terpenning, 1990) through base R
# stats::stl, extended to several cycles at once by fitting each cycle in
# turn on the series with the others removed, twice over, which is the MSTL
# procedure of Bandara, Hyndman, and Bergmeir (2025). The remainder is judged
# against a spread taken from its interquartile range. STL needs a regular
# grid and at least two full repeats of a cycle, and when either is missing
# the run is handed to the resistant method and says so.

detect_stl <- function(df, ex, sens, penalty) {
  slots <- max(ex$k) + 1L
  periods <- ex$periods[slots >= 2L * ex$periods]
  why <- NULL
  if (!isTRUE(ex$cad$regular)) why <- "STL needs readings on a regular step"
  else if (length(periods) == 0) why <- "STL needs a repeating cycle with at least two full repeats"
  else if (ex$n / slots < 0.8) why <- "STL needs a mostly complete grid, and more than a fifth of the readings are missing"
  grid_value <- NULL
  if (is.null(why)) {
    # Missing slots are filled by straight lines between their neighbors for
    # the fit only. The remainder is read back at observed readings alone,
    # so a filled slot can never become an event.
    grid_value <- if (slots == ex$n) df$value else
      stats::approx(ex$k, df$value, xout = 0:(slots - 1L), rule = 2)$y
    # The trend may bend within one and a half turns of the shortest cycle,
    # the width STL itself uses for a single cycle. Left to the longest
    # cycle, the trend for data taken every few minutes would span ten days
    # and smear every lasting change across a week of false flags.
    t_window <- as.integer(ceiling(1.5 * min(periods)))
    if (t_window %% 2L == 0L) t_window <- t_window + 1L
    seas <- matrix(0, slots, length(periods))
    trend <- NULL
    passes <- if (length(periods) > 1) 2L else 1L
    for (pass in seq_len(passes)) {
      for (j in seq_along(periods)) {
        others <- if (length(periods) > 1) rowSums(seas[, -j, drop = FALSE]) else 0
        fit <- tryCatch(stats::stl(stats::ts(grid_value - others, frequency = periods[j]),
                                   s.window = "periodic", t.window = t_window, robust = TRUE),
                        error = function(e) NULL)
        if (is.null(fit)) { why <- "STL could not fit this series"; break }
        # STL takes a periodic shape as the plain average at each position,
        # and from a handful of repeats that average memorizes noise the
        # same way a median does, so it is smoothed by the same rule.
        shape <- fit$time.series[seq_len(periods[j]), "seasonal"]
        shape <- smooth_cycle(as.numeric(shape), slots / periods[j])
        seas[, j] <- shape[(seq_len(slots) - 1L) %% periods[j] + 1L]
        trend <- fit$time.series[, "trend"]
      }
      if (!is.null(why)) break
    }
  }
  if (!is.null(why)) {
    out <- detect_resistant(df, ex, sens, penalty)
    out$fallback <- paste0(why, ", so this run used the resistant seasonal method instead.")
    return(out)
  }
  expected <- as.numeric(trend + rowSums(seas))[ex$k + 1L]
  remainder <- df$value - expected
  # The interquartile range divided by 1.349 matches the standard deviation
  # for normal data, so the Sensitivity setting means the same thing here as
  # it does for the other methods.
  qs <- unname(stats::quantile(remainder, c(0.25, 0.75)))
  wobble <- (qs[2] - qs[1]) / 1.349
  if (!is.finite(wobble) || wobble == 0) wobble <- ex$scale
  list(events = find_point_events(remainder / (wobble * sens)),
       expected = expected, scale = wobble,
       lo = expected - sens * wobble, hi = expected + sens * wobble,
       fallback = NULL)
}

# Method registry ----
# One place names every method and the function that runs it, so the
# controls, the dispatcher, and the agreement check never drift apart.

METHODS <- data.frame(
  key = c("resistant", "rolling_z", "stl"),
  label = c("Resistant seasonal", "Rolling z-score", "Seasonal decomposition"),
  fn = c("detect_resistant", "detect_rolling_z", "detect_stl"),
  uses_penalty = c(TRUE, FALSE, FALSE),
  blurb = c("Running medians learn the level and rhythm, and lasting level changes are found too. The default.",
            "Compares each reading with the readings just before it. Fast, and blind to rhythm.",
            "Loess decomposition of each rhythm (STL and MSTL). Needs two full cycles."),
  stringsAsFactors = FALSE)

method_label <- function(key) METHODS$label[match(key, METHODS$key)]

run_detector <- function(key, df, ex, sens, penalty) {
  get(METHODS$fn[match(key, METHODS$key)])(df, ex, sens, penalty)
}

# Event identity ----
# An id built from the event type and the time of its peak, so a decision
# made about an event survives a change of settings that finds it again.
# Only letters, digits, and hyphens appear, which keeps the id safe inside
# an element id and a CSS selector.
event_id <- function(type, stamp) {
  secs <- format(round(as.numeric(stamp)), scientific = FALSE, trim = TRUE)
  paste0("ev-", type, "-", gsub("-", "m", secs, fixed = TRUE))
}

# Full analysis ----

prepare_series <- function(df) {
  df <- df[order(df$stamp), c("stamp", "value"), drop = FALSE]
  df <- df[!duplicated(df$stamp), , drop = FALSE]
  rownames(df) <- NULL
  df
}

analyze_series <- function(df, sens = 4.5, penalty = 10, period_choice = "auto",
                           method = "resistant") {
  df <- prepare_series(df)
  # An unrecognized key falls back completely: reporting the requested name
  # beside results the default produced would misdescribe the run.
  if (!method %in% METHODS$key) method <- "resistant"
  cad <- infer_cadence(df$stamp)
  k <- grid_index(df$stamp, cad)
  # Two readings that round onto the same slot of the grid keep the first,
  # the same rule as two readings with the same timestamp.
  same_slot <- duplicated(k)
  if (any(same_slot)) { df <- df[!same_slot, , drop = FALSE]; k <- k[!same_slot] }
  rownames(df) <- NULL

  ex <- build_expected(df, k, cad, period_choice)
  out <- run_detector(method, df, ex, sens, penalty)
  ran <- if (is.null(out$fallback)) method else "resistant"

  ev <- out$events
  if (nrow(ev) > 0) {
    ev$size <- ifelse(ev$type == "shift", abs(ev$peak_score), abs(ev$peak_score) * sens)
    # Weight ranks events for the queue. A step is a lasting change, so it
    # counts double its size; a stretch counts by its size and grows with the
    # square root of its length, the way evidence from repeated readings does.
    ev$weight <- ifelse(ev$type == "shift", ev$size * 2, ev$size * sqrt(ev$len))
    ev <- ev[order(ev$start), , drop = FALSE]
    ev$id <- event_id(ev$type, df$stamp[ev$peak])
    rownames(ev) <- NULL
  } else {
    ev$size <- numeric(0); ev$weight <- numeric(0); ev$id <- character(0)
  }

  gap_steps <- c(1L, diff(k))
  series <- data.frame(stamp = df$stamp, value = df$value, k = k,
                       trend = out$trend %||% ex$parts$trend, expected = out$expected,
                       lo = out$lo, hi = out$hi, gap_before = gap_steps > 1L)

  # The share of movement the rhythm explains, read as the variance the
  # seasonal layer removes. It cannot pass one or fall below zero.
  season_share <- if (length(ex$periods) && stats::var(df$value) > 0) {
    max(0, min(1, 1 - stats::var(df$value - ex$parts$seasonal) / stats::var(df$value)))
  } else 0

  missing <- sum(pmax(0L, gap_steps - 1L))
  longest <- if (missing > 0) which.max(gap_steps) else NA_integer_

  list(
    series = series, events = ev,
    meta = list(
      n = nrow(df), from = min(df$stamp), to = max(df$stamp), cadence = cad,
      periods = ex$periods, cycles = ex$cycles, cycle_notes = ex$cycle_notes,
      scale = out$scale, sens = sens, penalty = penalty,
      period_choice = period_choice, method = ran, method_label = method_label(ran),
      requested = method, fallback = out$fallback, season_share = season_share,
      window = ex$parts$window, min_len = out$min_len %||% NA_integer_,
      merged = sum(same_slot), missing = missing,
      longest_gap = if (is.na(longest)) 0L else gap_steps[longest] - 1L,
      longest_gap_after = if (is.na(longest)) NA else df$stamp[longest - 1L]),
    ex = ex)
}

# Chance check ----
# How many readings would this setting flag in a series with the same
# length, gaps, rhythm, and usual variation as this one but no events? Each
# rehearsal builds such a series and runs the same method on it. The count
# answers the question a significance level is usually asked to answer, in
# readings, and measures the method as built. The seed is fixed so the same
# data always give the same answer, and the caller's random state is kept.

chance_check <- function(res, reps = NULL) {
  m <- res$meta
  if (m$n < 10) return(NULL)
  reps <- reps %||% (if (m$n <= 20000) 3L else 1L)
  had_seed <- exists(".Random.seed", envir = globalenv(), inherits = FALSE)
  if (had_seed) old_seed <- get(".Random.seed", envir = globalenv())
  on.exit(if (had_seed) assign(".Random.seed", old_seed, envir = globalenv())
          else rm(".Random.seed", envir = globalenv()))
  set.seed(20261208)
  # The baseline and spread come from the shared decomposition rather than
  # from the method being checked, so every method is rehearsed against the
  # same quiet series. A rolling baseline lags the rhythm, and rehearsing
  # with that lag built in would count the lag as chance.
  base <- res$ex$parts$trend + res$ex$parts$seasonal
  counts <- vapply(seq_len(reps), function(i) {
    fake <- data.frame(stamp = res$series$stamp, value = base + stats::rnorm(m$n, 0, res$ex$scale))
    r <- tryCatch(analyze_series(fake, m$sens, m$penalty, m$period_choice, m$method),
                  error = function(e) NULL)
    if (is.null(r)) return(NA_real_)
    e <- r$events
    sum(e$len[e$type != "shift"]) + sum(e$type == "shift")
  }, numeric(1))
  list(reps = reps, mean = mean(counts, na.rm = TRUE), per_10k = 1e4 * mean(counts, na.rm = TRUE) / m$n)
}

# Agreement ----
# One method crossing one line is a single check. The agreement check asks
# two more questions of every event: do the other methods also see something
# at that moment, and how far past the line does it sit. A lasting level
# change is asked a third: does it hold when twice the proof is demanded.

method_marks <- function(key, df, ex, sens, penalty) {
  out <- tryCatch(run_detector(key, df, ex, sens, penalty), error = function(e) NULL)
  if (is.null(out) || !is.null(out$fallback)) return(NULL)
  mark <- rep(FALSE, ex$n)
  ev <- out$events
  for (i in seq_len(nrow(ev))) {
    if (ev$type[i] == "shift") mark[ev$peak[i]] <- TRUE
    else mark[ev$start[i]:ev$end[i]] <- TRUE
  }
  mark
}

event_agreement <- function(res, df = res$series[, c("stamp", "value")]) {
  ev <- res$events; m <- res$meta; ex <- res$ex
  if (nrow(ev) == 0) return(ev)
  marks <- lapply(METHODS$key, function(key) {
    if (key == m$method) NULL else method_marks(key, df, ex, m$sens, m$penalty)
  })
  names(marks) <- METHODS$key
  available <- METHODS$key[vapply(METHODS$key, function(k) k == m$method || !is.null(marks[[k]]), logical(1))]
  min_len <- if (is.na(m$min_len)) 5L else m$min_len
  # A doubled shift caution is rerun once for the whole series, and each
  # shift asks whether a cut still lands near it.
  strict_cuts <- if (any(ev$type == "shift")) {
    detect_resistant(df, ex, m$sens, m$penalty * 2)$cuts
  } else integer(0)
  n <- m$n
  rows <- lapply(seq_len(nrow(ev)), function(i) {
    e <- ev[i, ]
    if (e$type == "shift") {
      lo <- max(1L, e$peak - 2L); hi <- min(n, e$peak + max(5L, min_len))
    } else {
      lo <- max(1L, e$start - 1L); hi <- min(n, e$end + 1L)
    }
    seen <- vapply(available, function(k) {
      if (k == m$method) TRUE else any(marks[[k]][lo:hi])
    }, logical(1))
    holds <- if (e$type == "shift") any(abs(strict_cuts + 1L - e$peak) <= min_len) else NA
    margin <- if (e$type == "shift") e$size / 2 else e$size / m$sens
    rating <- if (e$type == "shift") {
      if (isTRUE(holds) && margin >= 1.5) "strong" else if (isTRUE(holds) || margin >= 1.5) "moderate" else "weak"
    } else {
      if (sum(seen) >= 2 && margin >= 1.25) "strong"
      else if (sum(seen) == 1 && margin < 1.25) "weak" else "moderate"
    }
    data.frame(seen_by = paste(method_label(available[seen]), collapse = "|"),
               seen_n = sum(seen), seen_of = length(available), margin = margin,
               holds = holds, rating = rating, stringsAsFactors = FALSE)
  })
  cbind(ev, do.call(rbind, rows))
}

# Known events ----
# Things the reader already knows happened, such as a deploy, a holiday, or
# a price change. An event that overlaps one is labeled with it, one step of
# slack either side, so a reading taken just after a deploy still matches.

match_known <- function(events, series, known, step = NA_real_) {
  events$known <- rep("", nrow(events))
  if (nrow(events) == 0 || is.null(known) || nrow(known) == 0) return(events)
  slack <- if (is.finite(step)) step else 0
  ks <- as.numeric(known$start)
  ke <- ifelse(is.na(known$end), ks, as.numeric(known$end))
  for (i in seq_len(nrow(events))) {
    a <- as.numeric(series$stamp[events$start[i]]) - slack
    b <- as.numeric(series$stamp[events$end[i]]) + slack
    hit <- which(ks <= b & ke >= a)
    if (length(hit)) events$known[i] <- paste(known$label[hit], collapse = "; ")
  }
  events
}

`%||%` <- function(a, b) if (is.null(a) || length(a) == 0) b else a
