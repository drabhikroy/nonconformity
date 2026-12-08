# test_contrast.R
# Every text and mark pairing in the app, checked to WCAG 2.2 across all ten
# theme and color combinations, and the four event colors checked again
# under simulated color vision. The token values are parsed straight
# out of app.css through R/appearance.R, so this test reads exactly what the
# app ships, and an edit that dims a token or collapses two colors fails the
# build rather than reaching a reader.

suppressPackageStartupMessages(library(shiny))

source("R/appearance.R")

lin <- function(c) ifelse(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055)^2.4)
rgb_lin <- function(h) lin(as.numeric(grDevices::col2rgb(h)) / 255)
lum <- function(h) sum(c(0.2126, 0.7152, 0.0722) * rgb_lin(h))
ratio <- function(fg, bg) {
  a <- lum(fg); b <- lum(bg)
  (max(a, b) + 0.05) / (min(a, b) + 0.05)
}

# Machado, Oliveira, and Fernandes (2009) simulation matrices at full
# severity, applied in linear RGB.
CVD <- list(
  deutan = matrix(c(0.367322, 0.860646, -0.227968, 0.280085, 0.672501, 0.047413,
                    -0.011820, 0.042940, 0.968881), 3, byrow = TRUE),
  protan = matrix(c(0.152286, 1.052583, -0.204868, 0.114503, 0.786281, 0.099216,
                    -0.003882, -0.048116, 1.051998), 3, byrow = TRUE),
  tritan = matrix(c(1.255528, -0.076749, -0.178779, -0.078411, 0.930809, 0.147602,
                    0.004733, 0.691367, 0.303900), 3, byrow = TRUE))

# Oklab (Ottosson, 2020), where a distance tracks how different two colors
# look far better than a distance in RGB does.
oklab <- function(l) {
  l <- pmin(pmax(l, 0), 1)
  lms <- matrix(c(0.4122214708, 0.5363325363, 0.0514459929,
                  0.2119034982, 0.6806995451, 0.1073969566,
                  0.0883024619, 0.2817188376, 0.6299787005), 3, byrow = TRUE) %*% l
  lms <- sign(lms) * abs(lms)^(1 / 3)
  as.numeric(matrix(c(0.2104542553, 0.7936177850, -0.0040720468,
                      1.9779984951, -2.4285922050, 0.4505937099,
                      0.0259040371, 0.7827717662, -0.8086757660), 3, byrow = TRUE) %*% lms)
}
seen <- function(h, sim) {
  l <- rgb_lin(h)
  if (!is.null(sim)) l <- as.numeric(CVD[[sim]] %*% l)
  oklab(l)
}
gap <- function(a, b, sim) sqrt(sum((seen(a, sim) - seen(b, sim))^2))

pairs <- list(
  c("t", "bg"), c("t", "sf"), c("t", "sf2"),
  c("m", "bg"), c("m", "sf"), c("m", "sf2"),
  c("spike", "sf"), c("dip", "sf"), c("run", "sf"), c("shift", "sf"),
  c("spike", "bg"), c("dip", "bg"), c("run", "bg"), c("shift", "bg"),
  c("line", "sf"), c("good", "sf"), c("warn", "sf"),
  c("accent", "sf"), c("accent", "sf2"), c("focus", "sf"), c("focus", "sf2"),
  c("on-accent", "accent"))
# The event colors fill markers and the accent fills controls, so they are
# held to the 3 to 1 threshold for graphical objects. Everything else can
# carry text and is held to 4.5.
mark_tokens <- c("spike", "dip", "run", "shift", "line", "accent", "focus")
events <- c("spike", "dip", "run", "shift")

sim_for <- c(standard = NA, deutan = "deutan", protan = "protan",
             tritan = "tritan", mono = NA)

fails <- 0; checks <- 0
for (theme in c("dark", "light")) {
  for (pal in PALETTE_NAMES) {
    toks <- palette_tokens(theme, pal)
    for (p in pairs) {
      fg <- toks[[p[1]]]; bg <- toks[[p[2]]]
      if (is.null(fg) || is.null(bg)) {
        fails <- fails + 1
        cat(sprintf("FAIL  %s/%s missing --%s or --%s\n", theme, pal, p[1], p[2]))
        next
      }
      checks <- checks + 1
      lim <- if (p[1] %in% mark_tokens) 3 else 4.5
      r <- ratio(fg, bg)
      if (r < lim) {
        fails <- fails + 1
        cat(sprintf("FAIL  %s/%s  --%s on --%s = %.2f (need %.1f)\n", theme, pal, p[1], p[2], r, lim))
      }
    }
    # Every pair of event colors must stay apart for the reader each setting
    # is for, and for typical vision too. A distance of 0.10 in Oklab is a
    # difference noticed at a glance. Grays only rests on lightness, so its
    # grays need only 0.05 between neighbors, with the shapes doing the rest.
    floor <- if (pal == "mono") 0.05 else 0.10
    for (sim in unique(c(NA, sim_for[[pal]]))) {
      s <- if (is.na(sim)) NULL else sim
      for (pr in utils::combn(events, 2, simplify = FALSE)) {
        checks <- checks + 1
        g <- gap(toks[[pr[1]]], toks[[pr[2]]], s)
        if (g < floor) {
          fails <- fails + 1
          cat(sprintf("FAIL  %s/%s  %s and %s only %.3f apart under %s\n", theme, pal, pr[1], pr[2], g,
                      if (is.na(sim)) "typical vision" else sim))
        }
      }
    }
  }
}
cat(sprintf("\nContrast and separation: %d checks across 10 combinations, %d failures\n",
            checks, fails))
if (fails > 0) quit(status = 1)
