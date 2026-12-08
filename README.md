# Nonconformity

[![License](https://img.shields.io/badge/license-PolyForm%20Noncommercial%201.0.0-blue)](LICENSE.md)
[![Shiny](https://img.shields.io/badge/Shiny-R-276DC3?logo=r&logoColor=white)](#requirements)
[![Release](https://img.shields.io/github/v/release/drabhikroy/nonconformity)](https://github.com/drabhikroy/nonconformity/releases/latest)

Nonconformity is an open source R Shiny application for reviewing operational
time series, such as server load, transaction counts, response times, or
sensor readings, and identifying the moments that depart from the usual
pattern.

It learns the usual level and rhythm of a series and points to every moment
that breaks it: spikes, dips, sustained stretches, and lasting changes of
level. Then it walks you through each one until the review is done. For every
event you see what happened in plain words, whether several independent
checks agree, and whether it lines up with something you already knew about,
such as a deploy. You confirm it, mark it as expected, or dismiss it, with a
note, and take away a report.

Nothing leaves your computer. All calculations are performed locally.

![The Nonconformity review for the checkout response time sample: an
overview saying how many moments stood out, with tiles for progress, the
event to start with, and the chance check; the queue of events on the left,
each with a small picture of its moment; the chart of five weeks of readings
with each event marked by its own shape; and the event in focus with a close
up of its readings against the expected range](docs/screenshot-operator.png)

## What it does

Nonconformity can support reviews of:

- Server and system performance
- Transaction activity
- Sensor measurements
- Other operational time series with regular measurements

For each review it provides:

- **An overview** that says how many moments stood out and of what kind, how
  far the review has come, which event to start with, and what the chance
  check found.
- **A queue of events**, heaviest first, each marked by its own shape: a
  triangle for a spike, an inverted triangle for a dip, a bar for a sustained
  stretch, and a diamond for a level shift.
- **A close up and a plain explanation** of each event: a small chart of the
  readings around the moment against their expected range, with the observed
  reading, the expected level, and the size of the departure in multiples of
  the usual variation.
- **An agreement check** for each event: whether the other detection methods
  also see it, how far past the line it sits, and, for a level shift, whether
  it holds when twice the proof is demanded.
- **A chance check** that rehearses the method on quiet series built to match
  yours and says how many readings the current setting would flag by chance.
- **Decisions and notes**: confirm, mark as expected, or dismiss each event,
  with keyboard shortcuts for moving and deciding.
- **Known events**, such as deploys and holidays, added one at a time or from
  a file, which label the events they line up with.
- **Exports**: a printable report, the events as a CSV, the clean series, a
  standalone R script that reruns the analysis, and a saved review you can
  open later to pick up where you stopped.

## What it does not do

Nonconformity reviews one series at a time with classical, transparent
methods. The current version does not include:

- Forecasting future readings
- Live monitoring of a feed as readings arrive
- Detection across several series at once
- Machine learning detectors, whose verdicts cannot be explained reading by
  reading

## Requirements

R 4.1 or later, with:

- `shiny`
- `bslib`
- `jsonlite`
- `lubridate`

Three packages are optional, and the app runs without them: `curl` for the
local model, `readxl` for Excel files, and `haven` for SPSS and Stata files.

Install the required packages:

```r
install.packages(c("shiny", "bslib", "jsonlite", "lubridate"))
```

## Install

From the project folder:

```r
shiny::runApp(".", launch.browser = TRUE)
```

## Using Nonconformity

The app opens on a Start screen with three ways in: a sample, your own file,
or a review you saved earlier.

![The Nonconformity Start screen: the question "What changed, and when?", a
small chart with one reading breaking out of its expected range, and three
large choices to try a sample, open your own data, or continue a
review](docs/screenshot-start.png)

A typical review:

1. Open a sample or your own file, and confirm which columns hold the times
   and the readings.
2. Read the overview, then look over the queue of events and the chart.
3. Take the events one at a time. Read what happened and how well the checks
   agree, then confirm, expect, or dismiss each one, with a note.
4. Add known events, such as deploys, so the events they explain are labeled.
5. Take the report, the events, or the R script from Export.

The keys J and K move through the queue, C, E, and D decide, and N jumps to
the note. On the chart, Tab reaches the markers and the arrow keys move
between them.

Detection, in the review bar, holds the method, the sensitivity, the shift
caution, and the rhythm to remove, beside the chance check and the data check.

Help, in the header, groups its answers by the situation you are in, and a
Show me button walks through the parts of the screen an answer is about.

![Show me in Help: the window dimmed, a blue ringed oval around the three
ways in on the Start screen, and a card explaining
them](docs/screenshot-show-me.png)

## Your data

Nonconformity reads CSV, tab separated, Excel, SPSS, and Stata files up to
60 MB and 200,000 readings. A file needs one column of times and one column
of numbers, one reading per row. Other columns are ignored.

After a file loads, the app guesses which columns hold the times and the
readings and shows a preview before anything is analyzed. You can change
either choice. A file holding several series, such as one per host, works
too: choose the column that names the series, then pick one.

Times can be:

- ISO dates or datetimes, such as `2026-01-31` or `2026-01-31T14:00:00Z`
- Dates written with slashes, read month first or day first, whichever reads
  the whole column, with a note when the column reads either way
- Seconds or milliseconds since 1970

Times are read as written, so a file kept in local time keeps its own clock.

Readings written with thousands separators, a currency sign, or a percent
sign are read as the number they show. Rows with no readable time or no
number are left out and counted. Readings that share a time are kept first,
averaged, or added, as you choose.

The app finds the usual step between readings, from seconds to years, and
counts any missing readings. The chart breaks its line across a gap rather
than drawing straight through it.

R data files (`.rds`, `.RData`) are refused, because they can carry code that
runs when they are opened. Save the data as a CSV and load that instead.

A small example file is in `data/nonconformity_template.csv`.

## Local model

The local model is optional. The application performs every calculation and
explanation without it.

A local model running through Ollama can:

- Suggest likely causes for the event in focus, with one check to run next
- Summarize a finished review
- Draft an incident note
- Answer questions about the analysis

The model receives the analysis summary, the events with their sizes and
times, and your decisions and notes, never the readings themselves. It cannot
change a calculated value, and everything it writes is labeled with the model
that wrote it and kept apart from the computed text.

**Local model** in the header sets one up in three steps: use Ollama
installed on your computer or let the app download it into its own folder,
check the computer, with your permission, to see which models will run well,
then download, choose, or remove a model.

## Accessibility

Nonconformity is designed so detected events remain readable across
different visual settings.

Features include:

- Dark mode by default, with a light mode
- Five color settings: standard, deuteranopia, protanopia, tritanopia, and
  grays only
- WCAG 2.2 contrast checks across both themes and all five color settings,
  and checks that the four event colors stay apart under simulated color
  vision
- Event types represented through marker shape as well as color
- Keyboard review: shortcuts for moving and deciding, and markers on the
  chart reachable by Tab and the arrow keys
- Spoken announcements through a live region
- Visible keyboard focus
- Touch targets meeting accessibility size requirements
- Reduced motion support, including a still version of the Show me walk

## How it works

All three methods share one event format, so the queue, the chart, the
agreement check, the exports, and the optional model work the same whichever
one ran. Each reading is compared with its expected level and judged by how
many multiples of the usual variation it sits away. The usual variation is
measured with the median absolute deviation, which the very departures being
looked for cannot inflate.

### Resistant seasonal (default)

Uses a running median trend, a shape for each rhythm learned as the median
at each position of the cycle, and binary segmentation for lasting changes of
level. Each segment between level changes gets a trend of its own, so a step
never scatters false events around it. Median based calculations reduce the
effect of the same extreme values the app is designed to detect.

### Rolling z-score

Compares each reading with the median of the readings just before it, judged
against the typical size of recent misses, without assuming a rhythm. On
rhythmic data it flags the rhythm itself, which makes it a useful contrast in
the agreement check.

### Seasonal decomposition

Uses seasonal and trend decomposition with loess (STL) from base R, extended
to several rhythms at once in the manner of MSTL. It needs readings on a
regular step and two full turns of a rhythm, and when either is missing it
hands the run to the resistant method and says so.

### Rhythms and gaps

The rhythms worth removing follow from the step between readings: a daily
and a weekly rhythm for data taken every few minutes or hours, a weekly one
for daily data, and a yearly one for monthly data. Each rhythm is measured in
calendar time and placed on a regular grid, so a missing reading leaves a gap
rather than shifting the rhythm out of step. A rhythm is removed only when
the series covers four full turns of it.

### Understanding flagged events

Each event includes:

- The observed and expected values
- The size of the departure in multiples of the usual variation
- A plain language explanation
- The agreement check, rated strong, moderate, or weak
- Any known event it lines up with

The chance check, beside the settings, reruns the method on quiet series that
match yours in length, gaps, rhythm, and usual variation, and reports how
many readings it flagged. That count answers the question a significance
level is usually asked to answer, in readings rather than in a probability.

The R script in Export carries the detection code itself and reruns the
analysis in plain R on the clean series, with nothing else to install.

## For developers

### Project layout

```text
app.R                 page and server
R/info.R              name, tagline, version, and limits
R/engine.R            detection, agreement, chance check, known events
R/samples.R           built-in samples with planted events
R/formats.R           file readers, column guesses, and series building
R/prose.R             every sentence the app writes about a result
R/export.R            report, CSV files, R script, and saved reviews
R/appearance.R        color settings, read from the stylesheet
R/runtime.R           local model runtime setup
R/models.R            model catalog, preferences, and model requests
R/setup.R             the three step model setup dialog
R/start.R             Start screen
R/help.R              Help
R/show_me.R           parts of the screen for Show me
www/app.css           design system, themes, and colors
www/fonts/            bundled fonts and their license
www/ui.js             views, appearance, menus, and panels
www/chart.js          the chart and chart export
www/review.js         the queue, the event in focus, and decisions
www/tour.js           the short tour
www/guide.js          the Show me walk
data/                 example CSV file
docs/                 README screenshots
tests/                test suites
house-standards/      shared writing standards
```

### Tests and standards gates

Run the test suite with:

```bash
Rscript tests/run_tests.R
```

The test suite includes:

- Engine checks that confirm every planted event in every sample is found
  and nothing else, that data taken every few minutes and series with missing
  readings are measured correctly, that the chance check predicts quiet data,
  and that the exported script reruns in plain R and finds the same events
- Server checks that drive samples, uploads, settings outside their ranges,
  decisions, known events, saved reviews, and every export end to end
- Contrast checks across themes and color settings, and separation checks
  for the four event colors under simulated color vision
- Writing checks for source code and for every sentence the app produces at
  run time, from the shared copy in `house-standards/`
- Browser checks for the views, appearance, chart, review, keyboard
  shortcuts, tour, and Show me walk, including that hostile text reaches the
  page only as text
- Application startup checks, including that the page asks no other server
  for anything

The browser suite requires:

```bash
cd tests && npm install && cd ..
```

## Contributing

Issues and pull requests are welcome.

See [CONTRIBUTING.md](CONTRIBUTING.md) for testing requirements, writing
conventions, accessibility checks, and the process for adding a detection
method.

## Releases

Release history is available in [CHANGELOG.md](CHANGELOG.md).

## Citing

If this software supports published work, please cite it.

GitHub reads [CITATION.cff](CITATION.cff) and provides a formatted citation
from the repository sidebar.

## Credits and background

Nonconformity is written in [R](https://www.r-project.org/) and built on
[Shiny](https://shiny.posit.co/).

The detection engine uses base R only, including:

- `stats::runmed` for trend estimation
- `stats::stl` for seasonal decomposition
- A binary segmentation search for lasting level changes

The chart is hand built SVG, allowing each visual element and accessibility
feature to be controlled directly. The fonts are Inter, Fraunces, and IBM
Plex Mono, under the SIL Open Font License 1.1.

Tested against R 4.3 on Linux. Please include the output of `sessionInfo()`
with bug reports.

## License

[PolyForm Noncommercial License 1.0.0](LICENSE.md). The full text is also at
<https://polyformproject.org/licenses/noncommercial/1.0.0>.

Personal use, personal study, hobby projects, teaching, academic research, and
use by charitable, educational, nonprofit, public research, public health, and
government organizations are permitted. Commercial use is not permitted without
a separate license.

Required notice: Copyright 2026 Abhik Roy.
