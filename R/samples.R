# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# samples.R
# Four worked series with events planted at known places, so a first visit
# shows the whole review at work, the walkthrough can point at real events,
# and the tests can check that each planted event is found and nothing else.
# Each comes with the known events a team would already have written down.

utc_seq <- function(from, by_seconds, n) {
  as.POSIXct(from, tz = "UTC") + by_seconds * (seq_len(n) - 1)
}

# Hourly load on a web service for six weeks: a daily curve, quieter
# weekends, a one hour surge, a seven hour outage, and more capacity added
# near the end, which lifts the level for good.
sample_server_load <- function() {
  stamp <- utc_seq("2026-05-04 00:00:00", 3600, 24 * 42)
  hour <- as.POSIXlt(stamp)$hour
  weekend <- as.POSIXlt(stamp)$wday %in% c(0, 6)
  set.seed(42)
  value <- 370 + 120 * sin((hour - 6) / 24 * 2 * pi) + ifelse(weekend, -60, 25) +
    stats::rnorm(length(stamp), 0, 14)
  value[300] <- value[300] + 260
  value[520:526] <- value[520:526] - 190
  value[720:length(value)] <- value[720:length(value)] + 90
  data.frame(stamp = stamp, value = round(value, 1))
}

# Daily transactions for two years: a weekly rhythm on a slow climb, a
# payment outage, a second market opening, and a promotion day.
sample_transactions <- function() {
  stamp <- utc_seq("2024-07-01 00:00:00", 86400, 730)
  lift <- c(0.8, 1.0, 1.05, 1.05, 1.08, 1.25, 1.35)[as.POSIXlt(stamp)$wday + 1]
  set.seed(7)
  value <- (1800 + seq_along(stamp) * 1.1) * lift + stats::rnorm(length(stamp), 0, 90)
  value[178] <- value[178] * 0.35
  value[365:730] <- value[365:730] + 420
  value[540] <- value[540] * 1.8
  data.frame(stamp = stamp, value = round(value, 2))
}

# Room temperature every hour for three weeks: a daily swing, a cooling
# fault that holds the room warm for a day and a half, one faulty reading,
# and six hours when the sensor sent nothing.
sample_sensor <- function() {
  stamp <- utc_seq("2026-06-01 00:00:00", 3600, 24 * 21)
  hour <- as.POSIXlt(stamp)$hour
  set.seed(11)
  value <- 21.5 + 4.5 * sin((hour - 4) / 24 * 2 * pi) + stats::rnorm(length(stamp), 0, 0.5)
  value[200:230] <- value[200:230] + 6.5
  value[400] <- value[400] - 9
  keep <- !(seq_along(stamp) %in% 300:305)
  data.frame(stamp = stamp[keep], value = round(value[keep], 2))
}

# Checkout response time every five minutes for five weeks: busy hours are
# slower, a slow stretch hits one afternoon, and a cache change late in the
# fifth week makes everything faster from then on.
sample_latency <- function() {
  stamp <- utc_seq("2026-09-07 00:00:00", 300, 288 * 35)
  lt <- as.POSIXlt(stamp)
  minute_of_day <- lt$hour * 60 + lt$min
  weekend <- lt$wday %in% c(0, 6)
  set.seed(5)
  busy <- 60 * exp(-((minute_of_day - 14 * 60) / 180)^2)
  value <- 180 + busy * ifelse(weekend, 0.4, 1) + stats::rnorm(length(stamp), 0, 6)
  value[6650:6661] <- value[6650:6661] + 70
  value[8100] <- value[8100] + 95
  value[9000:length(value)] <- value[9000:length(value)] - 45
  data.frame(stamp = stamp, value = round(value, 1))
}

SAMPLES <- list(
  server = list(title = "Server load", sub = "Hourly for six weeks. A surge, an outage, and new capacity.",
                make = sample_server_load,
                known = data.frame(start = as.POSIXct("2026-06-02 23:00:00", tz = "UTC"),
                                   end = as.POSIXct(NA), label = "Two servers added",
                                   stringsAsFactors = FALSE)),
  latency = list(title = "Checkout response time", sub = "Every five minutes for five weeks. A slow afternoon and a cache change.",
                 make = sample_latency,
                 known = data.frame(start = as.POSIXct("2026-10-08 05:50:00", tz = "UTC"),
                                    end = as.POSIXct(NA), label = "Cache layer switched on",
                                    stringsAsFactors = FALSE)),
  transactions = list(title = "Daily transactions", sub = "Two years with a weekly rhythm. An outage, a launch, and a promotion.",
                      make = sample_transactions,
                      known = data.frame(start = as.POSIXct(c("2024-12-25", "2025-06-30", "2025-12-22"), tz = "UTC"),
                                         end = as.POSIXct(c(NA, NA, "2025-12-23"), tz = "UTC"),
                                         label = c("Payment provider outage", "Second market opened", "Year end promotion"),
                                         stringsAsFactors = FALSE)),
  sensor = list(title = "Room temperature", sub = "Hourly for three weeks. A cooling fault, a bad reading, and a gap.",
                make = sample_sensor,
                known = data.frame(start = as.POSIXct(character(0), tz = "UTC"),
                                   end = as.POSIXct(character(0), tz = "UTC"),
                                   label = character(0), stringsAsFactors = FALSE))
)
