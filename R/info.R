# Required Notice: Copyright Abhik Roy
# PolyForm Noncommercial License 1.0.0. See LICENSE.md.

# info.R
# The application constants: name, tagline, version, and where the latest
# release lives.
#
# These sit in a sourced file rather than at the top of app.R because Shiny
# sources app.R into an environment of its own, while source() called from
# inside app.R loads into the global environment. A function defined in R/
# cannot see a value assigned at the top of app.R, so anything both read
# belongs here.

APP_NAME    <- "Nonconformity"
APP_TAG     <- "Find where your data breaks its own pattern."
APP_VERSION <- "1.0.0"
APP_REPO    <- "https://github.com/drabhikroy/nonconformity"
APP_LATEST  <- paste0(APP_REPO, "/releases/latest")

# The largest file Shiny accepts, and the most readings one analysis takes.
# Past a few hundred thousand readings the browser chart and the trailing
# window method both slow to a crawl, and a series that long is better read
# after averaging to a coarser step.
MAX_UPLOAD_MB <- 60
MAX_READINGS  <- 200000
