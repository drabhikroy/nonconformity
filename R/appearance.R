# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# appearance.R
# The color settings, read straight from the stylesheet. Three places have to
# agree about what a color setting looks like: the stylesheet that applies
# it, the swatches that preview it in Settings, and the test that checks its
# contrast. Reading the hex values out of www/app.css in one function means
# the preview and the test can never describe colors the page does not show.

PALETTE_NAMES <- c("standard", "deutan", "protan", "tritan", "mono")
PALETTE_CLASS <- c(standard = "", deutan = "cb-deut", protan = "cb-prot",
                   tritan = "cb-trit", mono = "cb-mono")

PALETTE_LABELS <- list(
  standard = c("Standard", "The full range of hue, tuned for typical color vision."),
  deutan = c("Deuteranopia", "For readers who lose the red to green axis."),
  protan = c("Protanopia", "The same axis, with the red end darkened too."),
  tritan = c("Tritanopia", "For readers who lose the blue to yellow axis."),
  mono = c("Grays only", "No hue at all. Marker shapes carry the meaning."))

# The custom properties set inside one selector block of the stylesheet.
css_block <- function(css, selector) {
  start <- which(trimws(css) == paste(selector, "{"))[1]
  if (is.na(start)) return(list())
  end <- start + which(grepl("^\\}", css[(start + 1):length(css)]))[1]
  toks <- list()
  for (ln in css[start:end]) {
    m <- regmatches(ln, regexec("--([a-z0-9-]+):\\s*(#[0-9a-fA-F]{6})", ln))[[1]]
    if (length(m) == 3) toks[[m[2]]] <- m[3]
  }
  toks
}

# The full set of colors for one theme and setting, layered the way the
# cascade layers them: base, then the theme, then the setting, then the
# block that joins the light theme to the setting.
palette_tokens <- function(theme = "dark", palette = "standard",
                           css = readLines("www/app.css", warn = FALSE)) {
  layer <- function(toks, add) { for (k in names(add)) toks[[k]] <- add[[k]]; toks }
  toks <- css_block(css, ":root")
  if (theme == "light") toks <- layer(toks, css_block(css, "body.light-mode"))
  cls <- PALETTE_CLASS[[palette]]
  if (nzchar(cls)) {
    toks <- layer(toks, css_block(css, paste0("body.", cls)))
    if (theme == "light") toks <- layer(toks, css_block(css, paste0("body.light-mode.", cls)))
  }
  toks
}

# The marker shapes, one per kind of event, in a 16 unit box. The same
# shapes appear on the chart, in the queue, in Settings, and in the report.
MARKER_PATHS <- c(
  spike = "M8 1 L15 14 L1 14 Z",
  dip = "M1 2 L15 2 L8 15 Z",
  run = "M1 4.5 L15 4.5 L15 11.5 L1 11.5 Z",
  shift = "M8 1 L15 8 L8 15 L1 8 Z")

marker_svg <- function(type, fill = sprintf("var(--%s)", type), size = 16) {
  sprintf('<svg viewBox="0 0 16 16" width="%d" height="%d" aria-hidden="true"><path d="%s" fill="%s"/></svg>',
          size, size, MARKER_PATHS[[type]], fill)
}

# Four swatches per setting, each on its own marker shape, so a setting can
# be judged by eye before it is chosen. Both the dark and the light version
# are written, and the stylesheet shows the one that matches the page.
palette_swatch <- function(palette) {
  rows <- vapply(c("dark", "light"), function(theme) {
    toks <- palette_tokens(theme, palette)
    chips <- vapply(names(MARKER_PATHS), function(t) marker_svg(t, toks[[t]], 18), "")
    sprintf('<span class="swatch-row sw-%s">%s</span>', theme, paste(chips, collapse = ""))
  }, "")
  HTML(paste(rows, collapse = ""))
}
