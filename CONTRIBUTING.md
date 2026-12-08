# Contributing to Nonconformity

Thank you for considering a contribution. This is a noncommercial open source
project under the PolyForm Noncommercial License 1.0.0, and contributions are
accepted under those same terms.

## Before you start

Open an issue describing the change before writing code. A detection method,
an interface change, and a bug fix each want a different conversation, and an
issue saves you from building something that does not fit the design.

## Running the app

```r
shiny::runApp(".")
```

Requires R 4.1 or later with shiny, bslib, jsonlite, and lubridate. The curl,
readxl, and haven packages are optional.

## Running the tests

The browser suite needs jsdom, installed once inside `tests/`:

```bash
cd tests && npm install && cd ..
Rscript tests/run_tests.R
```

The gate must pass before a pull request is reviewed. It runs five suites and
a live boot:

- **Engine.** Every planted event in every sample is found, in the right
  place and direction, and nothing else. Data taken every few minutes and
  series with missing readings are measured against the noise they were built
  with. The chance check is held to what quiet data actually does. The
  exported R script is run in a clean R session and must find the same events.
- **Server.** The server function runs with simulated inputs: samples,
  uploads, settings outside their ranges, malformed decisions and known
  events, a saved review reopened, and every export written.
- **Contrast.** Every color pair that carries text or meaning is checked
  against WCAG 2.2 in all ten theme and color combinations, and the four event
  colors are checked for separation under simulated color vision.
- **Writing sweeps.** The house writing standards (no em or en dashes, no
  contractions, no blocked words, American spelling) across every file and
  every sentence the app can produce at run time, plus comment density. The
  rules live in `house-standards/`, the copy every app carries, so change them
  in the house-standards repository; this app's settings are in
  `standards.config.json`.
- **DOM.** The browser code under jsdom against the real page and a real
  payload, including keyboard review, the chart, the tour, the Show me walk,
  and hostile text that must reach the page only as text.
- **Live boot.** The app starts, serves its page, and asks no other server for
  anything.

## Adding a detection method

Methods are registered in one place. Add a row to `METHODS` in `R/engine.R`,
setting `uses_penalty` to `TRUE` only if the method reads the shift caution
setting, and write a function matching the detector contract documented above
the methods. A detector receives `(df, ex, sens, penalty)` and returns a list
with `events`, `expected`, `lo`, `hi`, `scale`, and `fallback`.

`lo` and `hi` are per reading rather than a single width, because a method
whose threshold moves from reading to reading would otherwise show marks
sitting inside its own band. `fallback` is `NULL` when the method ran as
itself, and a sentence saying why when it handed the run to another method.

The engine suite checks the band against the flags for every registered
method on every sample, so a new method is covered automatically, and the
agreement check and the chance check pick it up without further changes.

## Style

The codebase follows a few conventions that the sweeps enforce:

- No em dashes or en dashes anywhere, including comments.
- No contractions in code, comments, or interface text.
- Comments explain why a choice was made, not what the next line does.
- Comment density between ten and twenty five percent.
- Text from outside the app reaches the page through `textContent` or Shiny's
  escaping, never as markup.

## Accessibility

Accessibility is not a later pass. Any contribution that touches the interface
should preserve the following, all of which are checked or reviewed:

- Contrast at 4.5 to 1 for text and 3 to 1 for marks, across all themes and
  color settings.
- Meaning carried by shape as well as color.
- Keyboard reachability, with visible focus.
- Touch targets of at least 44 pixels.
- Motion that honors the reduced motion preference.
