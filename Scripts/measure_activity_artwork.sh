#!/bin/sh
# Measures how many of the first ten activity cards show a photo, and how many
# have a location, for a fixed sample of thirty cities including Zermatt. It
# runs the app's own activity pipeline on the check simulator with saved
# guides removed, so each city is built as a first visit would build it,
# retrying a city whose guide came back partial, and takes about ten minutes.
# Compare runs on the cities marked complete=true in both, because the live
# sources don't always answer in time. The results are recorded in
# docs/engineering/activity-artwork-research.md.
set -eu
cd "$(dirname "$0")/.."
log=$(mktemp)
trap 'rm -f "$log"' EXIT
measurement="Tourism BeatsTests/ActivityArtworkCoverageMeasurement.swift"
if [ $# -gt 0 ]; then
    set -- --rev "$1" --with "$measurement"
fi
if ! TEST_RUNNER_MEASURE_ACTIVITY_ARTWORK=1 \
    dev-harness run ios "$@" -- -only-testing:"Tourism BeatsTests/ActivityArtworkCoverageMeasurement" >"$log" 2>&1; then
    tail -40 "$log"
    echo "The measurement didn't finish." >&2
    exit 1
fi
grep '^ARTWORK_CITY ' "$log" | sed 's/^ARTWORK_CITY //'
total=$(sed -n 's/^ARTWORK_TOTAL //p' "$log" | tail -1)
if [ -z "$total" ]; then
    echo "The measurement didn't report a total." >&2
    exit 1
fi
echo "Total: $total"
