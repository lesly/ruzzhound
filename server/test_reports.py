import datetime
import http.client
import json
import os
import pathlib
import sys
import tempfile
import threading
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import reports  # noqa: E402

GOOD = {"app": "Weather Bar", "bundle": "com.example.weatherbar", "developer": "Example Ltd", "team": "ABCDE12345", "country": "RU"}
TODAY = datetime.date(2026, 12, 15)


class ReportsTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = os.path.join(folder.name, "reports.db")
        self.server = reports.serve(self.path, 0, "127.0.0.1")
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.totals.database.close)
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)

    def send(self, body, method="POST", path="/report", sender="203.0.113.5"):
        connection = http.client.HTTPConnection("127.0.0.1", self.server.server_port, timeout=5)
        body = body if isinstance(body, (bytes, type(None))) else json.dumps(body).encode()
        connection.request(method, path, body, {"CF-Connecting-IP": sender})
        status = connection.getresponse().status
        connection.close()
        return status

    def rows(self):
        return self.server.totals.database.execute("SELECT * FROM totals").fetchall()

    def test_keeps_totals_only(self):
        self.assertEqual([self.send(GOOD) for _ in range(3)], [204] * 3)
        self.assertEqual(self.send({**GOOD, "country": "BY"}), 204)
        rows = self.rows()
        self.assertEqual(sorted(row[-1] for row in rows), [1, 3])
        self.assertNotIn(b"203.0.113", pathlib.Path(self.path).read_bytes())

    def test_refuses_anything_unexpected(self):
        bad = [
            b"", b"{", b"[]", b"null", b"[" * 2000, {}, {**GOOD, "site": "example.ru"}, {k: v for k, v in GOOD.items() if k != "team"},
            {**GOOD, "app": ""}, {**GOOD, "app": "x" * 81}, {**GOOD, "app": "<b>x</b>"}, {**GOOD, "app": "a\nb"}, {**GOOD, "app": "a‮b"},
            {**GOOD, "app": 5}, {**GOOD, "bundle": "../etc"}, {**GOOD, "team": "abcde12345"}, {**GOOD, "country": "UA"}, {**GOOD, "app": "x" * 3000},
        ]
        for body in bad:
            self.assertIn(self.send(body), (400, 413), body)
        self.assertEqual(self.rows(), [])

    def test_accepts_names_in_any_language(self):
        self.assertEqual(self.send({**GOOD, "app": "Погода & Co.", "developer": "Приклад, ТОВ"}), 204)

    def test_has_nothing_to_read(self):
        self.assertEqual(self.send(None, "GET", "/health"), 200)
        for path in ("/", "/report", "/reports.db", "/health/../report"):
            self.assertEqual(self.send(None, "GET", path), 404)

    def test_health_check_cleans(self):
        self.server.totals.add(list(GOOD.values()), datetime.date(2020, 1, 1))
        self.assertEqual(self.send(None, "GET", "/health"), 200)
        self.assertEqual(self.rows(), [])

    def test_limits_one_sender(self):
        limits = reports.Limits()
        answers = [limits.allow("a", TODAY) for _ in range(reports.MAX_PER_SENDER + 1)]
        self.assertEqual(answers.count(True), reports.MAX_PER_SENDER)
        self.assertTrue(limits.allow("b", TODAY))
        self.assertTrue(limits.allow("a", TODAY + datetime.timedelta(days=1)))

    def test_forgets_old_months_and_stops_when_full(self):
        totals, report = self.server.totals, list(GOOD.values())
        for day in (datetime.date(2025, 12, 31), datetime.date(2026, 1, 1), TODAY):
            self.assertTrue(totals.add(report, day))
        totals.clean(TODAY)
        self.assertEqual([row[0] for row in self.rows()], ["2026-01", "2026-12"])
        totals.clean(datetime.date(2027, 1, 1))
        self.assertEqual([row[0] for row in self.rows()], ["2026-12"])
        totals.add(report, datetime.date(2027, 1, 1))
        original, reports.MAX_ROWS = reports.MAX_ROWS, 2
        self.addCleanup(setattr, reports, "MAX_ROWS", original)
        self.assertFalse(totals.add(["Other", *report[1:]], TODAY))
        self.assertTrue(totals.add(report, TODAY))  # one that is already there still counts


if __name__ == "__main__":
    unittest.main()
