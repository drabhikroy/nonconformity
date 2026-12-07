# Changelog

Notable changes to Nonconformity are recorded here. Releases before 0.2.2 are
described on the [releases page](https://github.com/drabhikroy/nonconformity/releases).

## [0.2.2] - 2026-12-06

### Security

- The chart tooltip now escapes the event title and time before showing them.
  Both come from the loaded file, so a file with markup in those columns could
  previously have placed that markup on the page.

### Changed

- The writing checks in `tests/test_sweeps.R` now run the shared house
  standards from `house-standards/`, the copy every app in the portfolio
  carries, with this app's settings in `standards.config.json`.
