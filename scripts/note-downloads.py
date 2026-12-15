#!/usr/bin/env python3
"""Adds one line to a table with GitHub's own download counts. Nobody is identified: these are totals.

    scripts/note-downloads.py <releases.json> <table.csv>

A running app reads the update file (appcast.xml) about once a day, so the reads since the line before are close to the
number of Macs with Ruzzhound. "Check now" and other visitors count too, so it is an estimate.
"""
import csv
import datetime
import json
import pathlib
import sys

COLUMNS = ["date", "installer downloads, total", "update checks, total", "new downloads", "new checks (about the active Macs)"]


def main(releases_file, table_file):
    releases = json.loads(pathlib.Path(releases_file).read_text())
    assets = [asset for release in releases for asset in release["assets"]]
    totals = [sum(a["download_count"] for a in assets if a["name"] == name) for name in ("Ruzzhound.dmg", "appcast.xml")]

    table = pathlib.Path(table_file)
    rows = list(csv.reader(table.open()))[1:] if table.exists() else []
    today = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
    rows = [row for row in rows if row[0] != today]  # a second run on one day replaces the first
    before = [int(value) for value in rows[-1][1:3]] if rows else totals
    rows.append([today, *totals, *(max(0, now - then) for now, then in zip(totals, before))])
    with table.open("w", newline="") as file:
        csv.writer(file, lineterminator="\n").writerows([COLUMNS, *rows])
    print(*rows[-1])


if __name__ == "__main__":
    main(*sys.argv[1:])
