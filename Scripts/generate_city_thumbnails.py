#!/usr/bin/env python3
"""Builds the tiny bundled city photos shown while the full photo loads.

Each city's photo in cities.json is downloaded at a small Wikimedia size,
shrunk with macOS `sips`, and saved as a JPEG named after the SHA-256 of its
URL, which is how `CityThumbnailStore` finds it in the app bundle.

Usage
    python3 Scripts/generate_city_thumbnails.py

Existing thumbnails are kept, so a rerun only fetches new or changed cities,
and files no city uses any more are removed.
"""

import hashlib
import json
import pathlib
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
CITIES = ROOT / "Tourism Beats" / "Resources" / "cities.json"
OUTPUT = ROOT / "Tourism Beats" / "Resources" / "CityThumbnails"

# Matches CityThumbnailStore in the app.
PREFIX = "city-thumbnail-"
LONGEST_SIDE = 48
JPEG_QUALITY = 60
# A standard Wikimedia thumbnail width, pre-rendered at its edge.
DOWNLOAD_WIDTH = "330px-"
USER_AGENT = "TourismBeatsThumbnailBuilder/1.0"


def file_name(url: str) -> str:
    return PREFIX + hashlib.sha256(url.encode()).hexdigest()[:16] + ".jpg"


def download_url(url: str) -> str:
    """A small Wikimedia thumbnail of the photo, since originals are large and rate limited."""
    if "/1280px-" in url:
        return url.replace("/1280px-", "/" + DOWNLOAD_WIDTH, 1)
    marker = "/wikipedia/commons/"
    if marker in url and "/thumb/" not in url:
        head, path = url.split(marker, 1)
        return f"{head}{marker}thumb/{path}/{DOWNLOAD_WIDTH}{path.rsplit('/', 1)[-1]}"
    return url


def fetch(url: str) -> bytes:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if attempt == 3 or error.code != 429:
                raise
            time.sleep(int(error.headers.get("Retry-After", "60")))
        except Exception:
            if attempt == 3:
                raise
            time.sleep(2 ** attempt)
    raise RuntimeError("unreachable")


def main() -> int:
    OUTPUT.mkdir(parents=True, exist_ok=True)
    urls = sorted({city["imageURL"] for city in json.loads(CITIES.read_text())})
    wanted = {file_name(url): url for url in urls}
    failures = []
    for name, url in wanted.items():
        target = OUTPUT / name
        if target.exists():
            continue
        try:
            data = fetch(download_url(url))
        except Exception as error:
            failures.append((url, error))
            continue
        with tempfile.NamedTemporaryFile(suffix=".img") as source:
            source.write(data)
            source.flush()
            subprocess.run(
                ["sips", "-Z", str(LONGEST_SIDE), "-s", "format", "jpeg",
                 "-s", "formatOptions", str(JPEG_QUALITY), source.name, "--out", str(target)],
                check=True, capture_output=True,
            )
        print(f"made {name}", flush=True)
        time.sleep(0.5)
    for stale in OUTPUT.glob(PREFIX + "*.jpg"):
        if stale.name not in wanted:
            stale.unlink()
    for url, error in failures:
        print(f"failed {url}: {error}", file=sys.stderr)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
