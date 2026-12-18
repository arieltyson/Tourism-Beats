#!/bin/sh
# Times how long WeatherKit takes to answer for twenty cities, asking for every
# forecast and for current conditions only, cold and repeated, with the app's
# own WeatherKit setup on the check simulator. It calls WeatherKit about sixty
# times, which counts against the app's monthly quota of 500,000 calls, and
# prints each city's timings and a median of each. The results are recorded in
# docs/engineering/weather-latency-research.md.
#
# Set DEVICE to a connected iPhone's identifier, from
# `xcrun devicectl list devices`, to measure on its own network instead, and
# REV to a commit, such as HEAD~1, to measure it rather than the working folder.
#
# With --screen it measures what a person sees instead: it opens eight cities
# in the app and records whether each weather card ever said it was loading,
# and how long after the tap it showed the weather.
set -eu
cd "$(dirname "$0")/.."
log=$(mktemp)
trap 'rm -f "$log"' EXIT
screen=${1:-}
if [ -n "${DEVICE:-}" ]; then
    set -- --set "destination=id=$DEVICE" -- -allowProvisioningUpdates
else
    set -- --
fi
if [ -n "${REV:-}" ]; then
    set -- --rev "$REV" "$@"
fi
if [ "$screen" = "--screen" ]; then
    started=$(date '+%Y-%m-%d %H:%M:%S')
    if ! TEST_RUNNER_MEASURE_WEATHER_SCREEN=1 \
        dev-harness run ios "$@" -only-testing:"Tourism BeatsUITests/WeatherWaitUITests" -skip-testing:"Tourism BeatsTests" >"$log" 2>&1; then
        tail -40 "$log"
        echo "The measurement didn't finish." >&2
        exit 1
    fi
    grep '^WEATHER_SCREEN ' "$log" | sed 's/^WEATHER_SCREEN //'
    if [ -n "${DEVICE:-}" ]; then
        # An iPhone's system log needs administrator rights to collect, so
        # the app keeps its timings in a file for this run, copied off here.
        echo "From the app's own record:"
        timings=$(mktemp -d)
        xcrun devicectl device copy from --device "$DEVICE" --domain-type appDataContainer \
            --domain-identifier com.arieljtyson.Tourism-Beats \
            --source Library/Caches/weather-timings.log --destination "$timings/weather-timings.log" >/dev/null
        cat "$timings/weather-timings.log"
        rm -rf "$timings"
    else
        # The app logs how long each city's weather took to reach its card,
        # which is finer than the UI test can see from outside.
        echo "From the app's own log:"
        xcrun simctl spawn "Tourism Beats Check" log show --start "$started" --style compact \
            --predicate 'subsystem == "com.arieljtyson.Tourism-Beats" AND category == "Weather"' |
            sed -n 's/.*Weather shown /Weather shown /p'
    fi
    exit 0
fi
if ! TEST_RUNNER_MEASURE_WEATHER=1 \
    dev-harness run ios "$@" -only-testing:"Tourism BeatsTests/WeatherTimingMeasurement" >"$log" 2>&1; then
    tail -40 "$log"
    echo "The measurement didn't finish." >&2
    exit 1
fi
sed -n 's/^WEATHER_FIRST_CALL_MS /First call of the launch, in ms: /p' "$log"
grep '^WEATHER_CITY ' "$log" | sed 's/^WEATHER_CITY //' | python3 -I -c '
import re, statistics, sys
rows = [dict(re.findall(r"(\w+)=(\d+)", line)) | {"city": line.split("city=", 1)[1].strip()} for line in sys.stdin]
for row in rows:
    print(row["city"], *(f"{key}={row[key]}" for key in ("everything_ms", "current_ms", "repeat_ms", "valid_s")))
if not rows:
    sys.exit("WeatherKit answered for no city.")
for key in ("everything_ms", "current_ms", "repeat_ms", "valid_s"):
    print(f"Median {key}: {statistics.median(int(row[key]) for row in rows)}")
'
