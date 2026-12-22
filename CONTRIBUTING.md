# Contributing

A device report is useful even if everything works. Include your KOReader build, screen dimensions, language, orientation and other interface plugins. Try setup, opening a book, both vertical gestures, changing a slider and resuming after sleep. Redact private data before sharing screenshots.

For code changes, open a focused pull request with a regression case under `tests/`. [Translation guide](translations/README.md).

## Build and test

Python 3.11+, curl and Docker with Linux ARM64 support. Run from the project root.

```sh
python3 scripts/locales.py
python3 scripts/package.py
python3 scripts/check.py --packaged -j 2 welcome update library themes aiinstalled
# All scenarios
python3 scripts/check.py --packaged -j 4 --name full
```

The first run downloads pinned upstream archives and the Debian container image. KOReader runs without network access, with disposable settings and sample documents. Reports and screenshots are under `.work/full/`. The tests never require a personal Assistant profile.

Every push to main or pull request builds a ZIP and runs smoke tests. A matching version tag such as `v0.3.0-beta.2` publishes a prerelease after those checks. Do not commit runtime, generated fixtures, logs or credentials.
