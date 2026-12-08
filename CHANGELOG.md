# Changelog

Notable changes to this project are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). Releases before
0.2.2 are described on the
[releases page](https://github.com/drabhikroy/nonconformity/releases).

## [1.0.0] - 2026-12-08

Nonconformity 1.0.0 is the first full release. It turns a list of flagged
moments into a review you can finish: every event in a queue, checked from
more than one angle, decided one at a time, and carried away as a report.

### Added

- An overview at the top of every review: how many moments stood out and of
  what kind, a ring that fills as events are decided, the event to start
  with, and what the chance check found.
- A close up of each event: the readings around the moment drawn against
  their expected range, and a small picture of the same stretch on every row
  of the queue.
- A review built around a queue of events. Each event comes into focus with
  a plain explanation, its size in multiples of the usual variation, and
  buttons to confirm it, mark it as expected, or dismiss it, with a note. The
  keys J and K move through the queue and C, E, and D decide.
- An agreement check for every event: whether the other methods also see it,
  how far past the line it sits, and, for a level shift, whether it holds when
  twice the proof is demanded, rated strong, moderate, or weak.
- A chance check that rehearses the method on quiet series matching yours in
  length, gaps, rhythm, and usual variation, and says how many readings the
  current setting flags by chance.
- Known events, such as deploys and holidays, added one at a time or from a
  file, marked along the top of the chart, and named on any event they line
  up with.
- Exports: a printable report with the chart and every decision, the events
  as a CSV, the clean series, a standalone R script that carries the detection
  code and reruns the analysis in plain R, and a saved review to open later.
- Excel, SPSS, Stata, and tab separated files alongside CSV, with a preview
  of what will be read, a choice of time and value columns, a choice of
  series in a file that holds several, and a rule for readings that share a
  time.
- A Start screen with three ways in: a sample, your own file, or a saved
  review. A fourth sample, checkout response time every five minutes.
- Help, grouped by situation, with a Show me button that walks through the
  parts of the screen an answer is about, and an About section with the
  version, license, and a link to the latest release.
- Settings with light and dark modes and five color settings, protanopia now
  separate from deuteranopia, each checked for contrast and for separation of
  the four event colors under simulated color vision.
- A local model setup in three steps: use Ollama installed on the computer or
  let the app download it into its own folder, check the computer with
  permission to see which models fit, then download, choose, or remove a
  model. The model can suggest causes for an event, summarize a review, draft
  an incident note, and answer questions.
- Fonts that ship with the app, so opening it contacts no font service.

### Changed

- Rhythms are measured in calendar time, so data taken every few minutes has
  its daily and weekly rhythm removed as readily as hourly or daily data.
- Readings sit on a regular grid, so missing readings leave gaps rather than
  moving the rhythm out of step, and the gaps are counted and shown on the
  chart.
- Seasonal decomposition removes every rhythm present, in the manner of MSTL,
  and says so when it hands a run to the resistant method.
- Each segment between level changes has a trend of its own, and readings on
  opposite sides of the expected level are always separate events.
- The detection engine is written in base R alone.

### Security

- Notes, labels, file names, and model answers reach the page and the report
  only as text, and the events CSV guards against spreadsheet formulas.
- Saved reviews are checked field by field when opened, and R data files are
  refused.
- The controls that download, start, or remove the local model act only for
  someone at the computer running the app.
- Releases are created as drafts and published by hand.

## [0.2.2] - 2026-12-06

### Security

- The chart tooltip now escapes the event title and time before showing them.
  Both come from the loaded file, so a file with markup in those columns could
  previously have placed that markup on the page.

### Changed

- The writing checks in `tests/test_sweeps.R` now run the shared house
  standards from `house-standards/`, the copy every app in the portfolio
  carries, with this app's settings in `standards.config.json`.
