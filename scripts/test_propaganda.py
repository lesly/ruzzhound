"""What takes a site off the list. Run: python3 scripts/test_propaganda.py"""
import importlib.util
import pathlib
import unittest

spec = importlib.util.spec_from_file_location("propaganda", pathlib.Path(__file__).with_name("make-propaganda.py"))
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)

DATED = {"approved": "x", "registered": "2025-01-01", "servers": ["a.ns"]}
RUSSIAN = {"approved": "x", "servers": ["ns.reg"], "network": "178.21."}
PROXIED = {"approved": "x", "servers": ["kate.ns.cloudflare.com"]}
SILENT = tool.SILENT
EMPTY = ([], [])


class WeeklyCheck(unittest.TestCase):
    def verdict(self, known, google, cloudflare, registry="same", strict=True, left_out=None):
        answers = dict(zip(tool.RESOLVERS, (google, cloudflare)))

        def lookup(site, kind, resolver):
            answer = answers[resolver]
            answer = answer if answer is SILENT else answer[0 if kind == "A" else 1]
            if answer is SILENT:
                raise tool.NoAnswer(resolver)
            return answer

        def registered(site, _):
            if registry is SILENT:
                raise tool.NoAnswer("registry")
            return known.get("registered") if registry == "same" else registry

        tool.lookup, tool.registered, tool.print = lookup, registered, lambda *_: None
        return tool.problem("example.com", known, strict, {}, left_out or {})

    def test_stays(self):
        good, moved = (["1.1.1.1"], ["a.ns"]), (["1.1.1.1"], ["b.ns"])
        for name, values in {
            "nothing changed": (DATED, good, good),
            "one empty answer": (DATED, EMPTY, good),
            "two different complaints": (DATED, EMPTY, moved),
            "one service sees other servers": (DATED, good, moved),
            "the other service is silent": (DATED, EMPTY, SILENT),
            "nobody answers": (DATED, SILENT, SILENT, SILENT),
            "the registry is silent": (DATED, good, good, SILENT),
            "one service answers half": (DATED, (SILENT, ["a.ns"]), EMPTY),
            "only the registry does not know it": (DATED, good, good, ""),
            "the registry publishes no date now": (DATED, good, good, None),
            "Cloudflare in two regions": (PROXIED, (["188.114.96.7"], PROXIED["servers"]), (["104.21.1.1"], PROXIED["servers"])),
        }.items():
            self.assertIsNone(self.verdict(*values), name)

    def test_goes(self):
        moved, elsewhere = (["1.1.1.1"], ["b.ns"]), (["9.9.9.9"], ["ns.reg"])
        good = (["1.1.1.1"], ["a.ns"])
        for name, values in {
            "gone for both": (DATED, EMPTY, EMPTY),
            "other servers for both": (DATED, moved, moved),
            "another network for both": (RUSSIAN, elsewhere, elsewhere),
            "one sees more than the other": (RUSSIAN, (["9.9.9.9"], ["b.ns"]), elsewhere),
            "another network for both, one name server question unanswered": (RUSSIAN, (["9.9.9.9"], SILENT), elsewhere),
            "other servers for both, one address question unanswered": (DATED, (SILENT, ["b.ns"]), moved),
            "registered again": (DATED, good, good, "2026-10-01"),
            "registered again, one service silent": (DATED, moved, SILENT, "2026-10-01"),
            "not registered, and one service does not find it": (DATED, EMPTY, SILENT, ""),
        }.items():
            self.assertIsNotNone(self.verdict(*values), name)

    def test_outlets(self):
        servers, both = (["178.21.1.1"], ["b.ns"]), (["9.9.9.9"], ["b.ns"])
        self.assertIsNone(self.verdict(RUSSIAN, servers, servers, strict=False))
        self.assertIsNone(self.verdict(RUSSIAN, (["9.9.9.9"], ["ns.reg"]), (["9.9.9.9"], ["ns.reg"]), strict=False))
        self.assertIsNotNone(self.verdict(RUSSIAN, both, both, strict=False))
        self.assertIsNone(self.verdict(RUSSIAN, (["9.9.9.9"], SILENT), both, strict=False))
        self.assertIsNotNone(self.verdict(PROXIED, both, both, strict=False))
        self.assertIsNone(self.verdict(DATED, both, both, strict=False))

    def test_stays_out_until_approved(self):
        good = (["1.1.1.1"], ["a.ns"])
        self.assertEqual(self.verdict(DATED, good, good, left_out={"example.com": {"approved": "x", "reason": "r"}}), "r")
        self.assertIsNone(self.verdict(DATED, good, good, left_out={"example.com": {"approved": "earlier", "reason": "r"}}))


if __name__ == "__main__":
    unittest.main()
