#!/bin/sh
# Uploads debug symbols (dSYMs) to Sentry so native crash reports are
# symbolicated. Wired into the app target's "Upload dSYMs to Sentry" Run Script
# build phase.
#
# Auth: sentry-cli reads the org auth token from .sentryclirc (gitignored, at the
# repo root) or the SENTRY_AUTH_TOKEN environment variable — never from this
# file. The EU region is embedded in the sntrys_ org token, so no --url flag is
# needed.
#
# Skipped for Debug builds (Sentry isn't started there anyway).
set -eu

if [ "${CONFIGURATION}" = "Debug" ]; then
  echo "note: Debug build — skipping Sentry dSYM upload"
  exit 0
fi

# Xcode build phases run with a minimal PATH; add the common Homebrew locations.
export PATH="${PATH}:/opt/homebrew/bin:/usr/local/bin"

if ! command -v sentry-cli >/dev/null 2>&1; then
  echo "warning: sentry-cli not found — skipping dSYM upload. Install with: brew install getsentry/tools/sentry-cli"
  exit 0
fi

sentry-cli debug-files upload \
  --org rj-labs-1o \
  --project pixfin \
  "${DWARF_DSYM_FOLDER_PATH}"
