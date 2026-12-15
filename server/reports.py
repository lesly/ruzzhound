"""Receives the app reports that people send from Ruzzhound by hand, and keeps totals only.

POST /report  one JSON object: app, bundle, developer, team, country
GET  /health

It stores no time, no IP address and no single report, only "this app was reported so many times this month". Nothing can
be read back over the internet: scripts/reports.sh reads the totals on the server itself. A report proves nothing, since
anyone can send one, so a person checks every app before it is named anywhere.

Only Python's standard library is needed. Tests: python3 -m unittest discover server
"""
import collections
import datetime
import hashlib
import http.server
import json
import os
import re
import secrets
import sqlite3
import sys
import threading

MAX_BODY = 2048
MAX_PER_SENDER = 40  # a day
MAX_PER_DAY = 20_000
MAX_ROWS = 50_000
MONTHS_KEPT = 12  # this one included

NAME = re.compile(r"[^\x00-\x1f\x7f-\x9f​-‏ -‮⁠-⁯﻿<>]{1,80}")
FIELDS = {
    "app": NAME,
    "bundle": re.compile(r"[A-Za-z0-9][A-Za-z0-9.-]{2,154}"),
    "developer": NAME,
    "team": re.compile(r"[A-Z0-9]{10}"),
    "country": re.compile(r"RU|BY|IR|KP"),
}


def checked(body):
    """The report's fields in order, or None when anything is off."""
    try:
        report = json.loads(body)
    except (ValueError, RecursionError):
        return None
    if not isinstance(report, dict) or report.keys() != FIELDS.keys():
        return None
    values = [report[name] for name in FIELDS]
    if not all(isinstance(value, str) and pattern.fullmatch(value) for value, pattern in zip(values, FIELDS.values())):
        return None
    return values


def utc_today():
    return datetime.datetime.now(datetime.timezone.utc).date()


class Totals:
    def __init__(self, path):
        self.lock = threading.Lock()
        self.database = sqlite3.connect(path, check_same_thread=False)
        self.database.execute(
            "CREATE TABLE IF NOT EXISTS totals (month TEXT, app TEXT, bundle TEXT, developer TEXT, team TEXT, country TEXT,"
            " count INTEGER NOT NULL, PRIMARY KEY (month, app, bundle, developer, team, country)) WITHOUT ROWID")
        self.database.commit()

    def add(self, report, today):
        """False when the table is full."""
        month = f"{today:%Y-%m}"
        with self.lock, self.database:
            changed = self.database.execute(
                "UPDATE totals SET count = count + 1 WHERE (month, app, bundle, developer, team, country) = (?,?,?,?,?,?)",
                (month, *report)).rowcount
            if changed:
                return True
            if self.database.execute("SELECT COUNT(*) FROM totals").fetchone()[0] >= MAX_ROWS:
                return False
            self.database.execute("INSERT INTO totals VALUES (?,?,?,?,?,?,1)", (month, *report))
            return True

    def clean(self, today):
        """Deletes old months. The health check calls this every minute, so it also happens when no report comes in."""
        months = today.year * 12 + today.month - 1 - (MONTHS_KEPT - 1)
        with self.lock, self.database:
            self.database.execute("DELETE FROM totals WHERE month < ?", (f"{months // 12}-{months % 12 + 1:02d}",))


class Limits:
    """Counts senders for one day, in memory. The salt changes every day, so a sender cannot be recognized the next."""

    def __init__(self):
        self.lock = threading.Lock()
        self.day = None

    def allow(self, sender, today):
        with self.lock:
            if self.day != today:
                self.day, self.salt, self.senders, self.total = today, secrets.token_bytes(16), collections.Counter(), 0
            key = hashlib.sha256(self.salt + sender.encode()).digest()[:8]
            if self.total >= MAX_PER_DAY or self.senders[key] >= MAX_PER_SENDER:
                return False
            self.senders[key] += 1
            self.total += 1
            return True


class Handler(http.server.BaseHTTPRequestHandler):
    timeout = 10
    server_version, sys_version = "Ruzzhound", ""

    def do_GET(self):
        if self.path != "/health":
            return self.answer(404)
        try:
            self.server.totals.clean(utc_today())
        except sqlite3.Error:
            return self.answer(503)
        self.answer(200)

    def do_POST(self):
        if self.path != "/report":
            return self.answer(404)
        length = self.headers.get("Content-Length", "")
        if not length.isascii() or not length.isdigit() or not 0 < int(length) <= MAX_BODY:
            return self.answer(413)
        today = utc_today()
        # The tunnel sets this header, and the container can only be reached through the tunnel.
        if not self.server.limits.allow(self.headers.get("CF-Connecting-IP", ""), today):
            return self.answer(429)
        report = checked(self.rfile.read(int(length)))
        if report is None:
            return self.answer(400)
        self.answer(204 if self.server.totals.add(report, today) else 503)

    def answer(self, status):
        self.close_connection = True
        self.send_response_only(status)
        self.send_header("Connection", "close")
        if status != 204:
            self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *arguments):
        """No request log, because it would hold IP addresses."""


def serve(path, port, host="0.0.0.0"):
    server = http.server.ThreadingHTTPServer((host, port), Handler)
    server.daemon_threads = True
    server.totals, server.limits = Totals(path), Limits()
    return server


def show(path):
    database = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    rows = database.execute(
        "SELECT SUM(count) AS reports, app, bundle, developer, team, GROUP_CONCAT(DISTINCT country), MAX(month) FROM totals"
        " GROUP BY app, bundle, developer, team ORDER BY reports DESC LIMIT 200").fetchall()
    for row in rows or [("No reports yet",)]:
        print(*row, sep="  |  ")


if __name__ == "__main__":
    file = os.environ.get("REPORTS_FILE", "/data/reports.db")
    if sys.argv[1:] == ["show"]:
        show(file)
    else:
        serve(file, 8080).serve_forever()
