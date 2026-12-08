# Security

## What Nonconformity is exposed to

Nonconformity is a Shiny application that runs on your own computer. It reads
a data file you choose, computes every statistic locally, and can optionally
talk to a language model running on the same machine. Four things reach it
from outside its own code: the contents of an uploaded file, a saved review or
a list of known events you open, the notes and settings a reader types, and,
if one is set up, the answer a local model sends back.

## What the code does about it

**Uploaded files are data, never code.**

- R data files (`.rds`, `.RData`) are refused, because opening one can run
  code stored inside it. CSV, tab separated, Excel, SPSS, and Stata files are
  read with base R, readxl, and haven, which parse data only.
- Uploads are capped at 60 MB before they reach R, and a series at 200,000
  readings.
- Every value from a file, every note, and every known event label reaches the
  page through Shiny's escaping or through `textContent` in the browser code.
  Nothing from outside is inserted as markup.

**Saved reviews are checked field by field.** A review file is read as JSON,
capped at 5 MB, and every field is checked for its type and length before it
is used: event ids must have the shape the app makes, a decision must be one
of four words, settings must fall in their ranges, and text is cut to a fixed
length with control characters removed. Anything that fails is dropped.

**Exports keep text as text.** The report escapes every piece of text and
loads nothing from another server. The events CSV prefixes any cell that
begins like a spreadsheet formula, so it opens as text. The R script writes
settings as escaped string literals or plain finite numbers, and keeps the
source name inside a comment with line breaks removed.

**Settings are checked for shape before they are used or stored.** Every
setting from the page is held to its range or its list, the model address
must be a plain `http` or `https` address, and the model name must look like a
model name before either is handed to curl or to another program. Preferences
live in the configuration folder R provides for this app, and a damaged file
falls back to defaults.

**The local model is optional, local, and fenced.** It receives the analysis
summary, the events, and the reviewer's decisions and notes, never the
readings themselves. Its answers are shown as plain text, labeled with the
model that wrote them, and can never change a number. If the address in
Settings names another computer, the app says so before anything is sent
there.

**Setting up the model acts only for someone at the computer.** Downloading
the runtime, starting it, reading the hardware report, and removing models are
refused when the session arrives over a network or through a proxy, judged from
the socket rather than from anything the page sends. The managed download is
checked against the checksum the vendor publishes before it is opened, its
archive is checked for paths and links that would land outside its own folder,
and it installs nothing outside this app's data folder. Model names passed to
the runtime are validated and quoted for the shell.

**Nothing else leaves the machine.** The fonts and scripts ship inside the app,
so opening it contacts no other server, and there is no analytics, account, or
update check.

**The release pipeline is locked down.** Every GitHub Action is pinned to a
full commit, workflows read the repository unless they publish, Dependabot
watches the pins, and a release is created as a draft that a person publishes
by hand.

## Reporting a problem

Open a private security advisory through the repository, or a normal issue if
the problem is not sensitive. Please include the version, what you did, and
what you saw, and, if the local model is involved, the model address you had
configured.

## Scope

In scope: anything that lets an uploaded file, a saved review, or a known
events list run code, reach the page or the report as markup, or change a
computed value; anything that sends the readings to the model; and anything
that lets someone other than the person at the computer download, start, or
remove the model runtime. Out of scope: Ollama itself, which is reported to
its own maintainers, and anything that requires an attacker to already be
running code on the same machine or to have edited the model address
themselves.
