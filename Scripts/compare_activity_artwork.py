#!/usr/bin/env python3
"""Compares two outputs of measure_activity_artwork.sh on the cities whose
guides were complete in both runs, because a guide built while OpenStreetMap
was too slow lists different places and can't be compared.

    Scripts/compare_activity_artwork.py before.txt after.txt
"""
import re
import sys

LINE = re.compile(r"(.*) complete=(\w+) cards=(\d+) photos=(\d+) placed=(\d+)$")


def load(path):
    runs = {}
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            match = LINE.match(line.strip())
            if match:
                city, complete, cards, photos, placed = match.groups()
                runs[city] = (complete == "true", int(cards), int(photos), int(placed))
    return runs


def main(before_path, after_path):
    before, after = load(before_path), load(after_path)
    cities = sorted(c for c in before if before[c][0] and after.get(c, (False,))[0])
    if not cities:
        sys.exit("No city was complete in both runs, so there's nothing to compare.")
    for name, runs in (("Before", before), ("After", after)):
        cards = sum(runs[c][1] for c in cities)
        photos = sum(runs[c][2] for c in cities)
        placed = sum(runs[c][3] for c in cities)
        print(f"{name}: {photos} of {cards} cards show a photo ({photos / cards:.0%}), and {placed} have a location ({placed / cards:.0%})")
    print(f"Compared on the {len(cities)} cities that were complete in both runs.")
    for city in cities:
        if before[city][2] != after[city][2]:
            print(f"  {city}: {before[city][2]} to {after[city][2]} photos")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__.strip())
    main(sys.argv[1], sys.argv[2])
