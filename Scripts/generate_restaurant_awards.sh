#!/bin/sh
# Rebuilds Tourism Beats/Resources/restaurant_awards.json, the Michelin stars,
# awards and Wikipedia articles of every city's notable restaurants, from
# Wikidata. It runs the app's own Wikidata code on the check simulator, one
# city at a time, which takes about six minutes. Run it before each release.
set -eu
cd "$(dirname "$0")/.."
log=$(mktemp)
trap 'rm -f "$log"' EXIT
if ! TEST_RUNNER_GENERATE_AWARD_SNAPSHOT=1 \
    dev-harness run ios -- -only-testing:"Tourism BeatsTests/RestaurantAwardSnapshotGenerator" >"$log" 2>&1; then
    tail -40 "$log"
    echo "The awards weren't generated." >&2
    exit 1
fi
generated=$(sed -n 's/^AWARD_SNAPSHOT_FILE //p' "$log" | tail -1)
if [ -z "$generated" ] || [ ! -s "$generated" ]; then
    echo "The generator didn't say where it wrote the awards." >&2
    exit 1
fi
cp "$generated" "Tourism Beats/Resources/restaurant_awards.json"
echo "Wrote Tourism Beats/Resources/restaurant_awards.json"
