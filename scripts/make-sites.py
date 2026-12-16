#!/usr/bin/env python3
"""Builds Ruzzhound's list of site names from public data.

    scripts/make-sites.py <output file> [<previous list>]

The names come from v2fly/domain-list-community (https://github.com/v2fly/domain-list-community, MIT License), where many
people keep the sites of each company up to date. The website workflow runs this every Monday, so a new site of a company
below arrives without any work here. Names under .ru, .by and the like need no line: the app knows those endings.

COMPANIES says which companies count: based in the country, or owned by a company that is. Where that is disputed the
company stays out, and so do services where people all over the world put their own sites. NEVER takes single names out.

With a previous list it stops when the new one is less than half or more than twice as long. The app checks the result
again before it uses it, see Core/Sources/RuzzhoundCore/SiteNames.swift. Only Python's standard library is needed.
"""
import pathlib
import re
import sys
import time
import urllib.request

SOURCE = "https://raw.githubusercontent.com/v2fly/domain-list-community/master/data/"
# The names of files in the source.
COMPANIES = {
    "RU": [
        "yandex", "vk", "ok", "mailru-group", "kaspersky", "drweb", "positive-technologies", "rt", "rossiyasegodnya",
        "sberbank", "2gis", "tbank-ru", "megafon", "mts-ru", "wildberries", "ozon", "avito", "cian", "mvideo", "magnit", "x5",
        "okko", "rutube", "gismeteo", "kontur", "mindbox", "carrotquest", "beget", "selectel", "timeweb", "regru",
    ],
    "BY": [],
    "IR": [],
    "KP": [],
}
# Sites of companies that the source does not have, or only in a list with many others.
MORE = {
    "RU": [
        "tass.com", "gazprom.com", "lukoil.com", "rosneft.com",  # state news agency, oil and gas
        "gazprombank.com", "vtb.com", "moex.com", "koronapay.com",  # banks, the Moscow exchange, money transfers
        "jivosite.com", "sber.pro", "sbercloud.tech",  # Sber
        "roistat.com", "flocktory.com",  # statistics and messages inside websites
        "ivi.tv", "ivicdn.tv", "premier.one", "ngenix.net", "ddos-guard.net",
    ],
    "BY": [],
    # Aparat, Filimo, Digikala, the messengers Eitaa and Bale, and state television.
    "IR": ["aparat.com", "filimo.com", "digikala.com", "eitaa.com", "bale.ai", "presstv.com"],
    "KP": [],
}
NEVER = [
    "my.games", "dev-my.games", "prod-my.games", "dev-my.com", "it-territory.com", "pixonic.com", "knightspeak.com",  # sold in 2022
    "boosty.to", "donationalerts.com", "memealerts.com",  # people all over the world are paid through these
    "support-uber.com",  # carries the name of another company
    "telega.info", "telega.me", "dahlmessenger.com", "aodahl.com",  # messengers, owner not clear
    "algoritmika.org", "yclients.com", "youla.io", "tarantool.io",
    "x5.com",  # the former owner in Amsterdam, which lost the Russian company in 2024
    "ewisdom.us.kg",  # no sign that it belongs to Ozon
    # Customers of Russian hosting companies put their own sites under these. Those in Russia are caught by their address.
    "twc1.net", "beget.tech", "beget.app", "begetcdn.cloud", "selcdn.net", "yandexcloud.net",
    # Not a company's own site, but a place at a global service.
    "akamaized.net", "amazonaws.com", "cloudfront.net",
]
# The endings that SiteNames.swift knows.
ENDINGS = {
    "ru", "su", "moscow", "tatar", "yandex", "xn--p1ai", "xn--p1acf", "xn--d1acj3b", "xn--80adxhks", "by", "xn--90ais", "ir",
    "xn--mgba3a4f16a", "kp",
}
SITE = re.compile(r"(?!-)[a-z0-9-]{1,63}(?<!-)(\.(?!-)[a-z0-9-]{1,63}(?<!-))+")


def download(name):
    request = urllib.request.Request(SOURCE + name, headers={"User-Agent": "Ruzzhound list builder"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=60) as answer:
                return answer.read().decode()
        except OSError:
            if attempt == 3:
                raise
        time.sleep(10 * (attempt + 1))


def under(site, others):
    """The site itself or a name above it is in `others`."""
    parts = site.split(".")
    return any(".".join(parts[index:]) in others for index in range(len(parts)))


def sites(text):
    """One name on a line, with a comment, marks or "full:" around it. Patterns and references to other files stay out."""
    for line in text.splitlines():
        words = line.split("#")[0].split()
        name = words[0].lower().removeprefix("domain:").removeprefix("full:") if words else ""
        if SITE.fullmatch(name):
            yield name


def count(path):
    lines = pathlib.Path(path).read_text().splitlines()
    return sum(1 for line in lines[1:-1] if line and line[0] not in "#[")


def main(output, previous=None):
    lines = [
        f"ruzzhound-sites 1 {int(time.time())}",
        "# Made by scripts/make-sites.py from v2fly/domain-list-community, MIT License, Copyright (c) 2018-2019 V2Ray.",
    ]
    total = 0
    for country, companies in COMPANIES.items():
        lines.append(f"[{country}]")
        taken = set()
        for title, names in [(name, list(sites(download(name)))) for name in companies] + [("more", MORE[country])]:
            # Ukraine is never a target.
            names = {name for name in names if name.split(".")[-1] not in ENDINGS | {"ua"} and not under(name, NEVER)}
            names = {name for name in names - taken if not under(name.split(".", 1)[1], names | taken)}
            if title != "more" and not names:
                print(f"{title}: nothing that the endings do not cover")
            if names:
                lines += [f"# {title}", *sorted(names)]
            taken |= names
        total += len(taken)
        print(f"{country}: {len(taken)} sites")
    if total < 100:
        raise SystemExit("that is far too short")
    if previous and not count(previous) / 2 <= total <= count(previous) * 2:
        raise SystemExit(f"{total} sites, but {count(previous)} before: look at it before it goes online")
    pathlib.Path(output).write_text("\n".join([*lines, "end"]) + "\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
