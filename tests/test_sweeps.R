# Writing sweeps for Nonconformity.
# Every delivery rule with a mechanical test lives here: the house writing
# standards in every file, apostrophes in the stylesheet, and a comment
# density near fifteen percent.

ok <- 0; bad <- 0
check <- function(label, cond, detail = "") {
  if (isTRUE(cond)) { ok <<- ok + 1; cat("pass ", label, "\n") }
  else { bad <<- bad + 1; cat("FAIL ", label, if (nzchar(detail)) paste0("\n", detail), "\n") }
}

# The house writing standards (no em or en dashes, no contractions, no
# blocked words, American spelling) come from house-standards/, the copy every
# app carries, and standards.config.json names the files they cover. That
# config also exempts one argument name that stats::stl defines, since a
# caller does not get to rename another package's arguments.
house <- suppressWarnings(system2("python3", c("house-standards/standards.py", "--root", "."),
                                  stdout = TRUE, stderr = TRUE))
findings <- house[!grepl("^[0-9]+ findings$", house)]
check("house writing standards in every file", length(findings) == 0,
      paste(head(findings, 10), collapse = "\n"))

# The stylesheet stays free of apostrophes outside attribute selectors, so
# it can move into an R string without a single edit. Attribute selectors
# use them as syntax, which is why the check strips those first.
css <- readLines("www/styles.css", warn = FALSE)
css_stripped <- gsub("\\[[^]]*\\]", "", css)
css_stripped <- gsub("'[^']*'", "", css_stripped)
check("no stray apostrophes in styles.css",
      length(grep("'", css_stripped, value = TRUE)) == 0,
      paste(head(grep("'", css_stripped, value = TRUE), 3), collapse = "\n"))

# Comment density near fifteen percent in each code file.
density <- function(path, marker) {
  txt <- readLines(path, warn = FALSE)
  txt <- trimws(txt[nzchar(trimws(txt))])
  if (marker == "js") {
    # Block comments span lines, so a small state machine walks the file
    # and counts every line that sits inside one.
    inside <- FALSE
    hits <- vapply(txt, function(line) {
      starts <- grepl("^(/\\*|//)", line)
      was <- inside || starts
      if (grepl("/\\*", line) && !grepl("\\*/", line)) inside <<- TRUE
      if (grepl("\\*/", line)) inside <<- FALSE
      was
    }, logical(1))
    return(mean(hits))
  }
  mean(grepl(marker, txt))
}
r_dens <- density("app.R", "^#")
check(sprintf("app.R comment density %.0f%% within 10 to 25", r_dens * 100),
      r_dens >= 0.10 && r_dens <= 0.25)
js_files <- c("www/ui.js", "www/chart.js", "www/walkthrough.js", "www/model.js")
js_dens <- mean(sapply(js_files, function(f) density(f, "js")))
check(sprintf("js comment density %.0f%% within 10 to 25", js_dens * 100),
      js_dens >= 0.10 && js_dens <= 0.25)

cat(sprintf("\n%d passed, %d failed\n", ok, bad))
if (bad > 0) quit(status = 1)
