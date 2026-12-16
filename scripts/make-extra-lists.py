#!/usr/bin/env python3
"""Builds Ruzzhound's second address list from DB-IP Lite (https://db-ip.com, CC BY 4.0).

    scripts/make-extra-lists.py <output file>

IPdeny says where an address block is registered. This list adds the addresses that DB-IP says are used in one of the
countries, and those of networks that are registered there, wherever they are used: Russian hosting companies use blocks
from other countries and data centers abroad. It is partly an estimate, so it is careful. An address is left out when:

- any source connects it to Ukraine: the registries, IPdeny, DB-IP, or the owner of its network
- nobody is known to run its network
- a global company runs it, because everyday services depend on those
- it is smaller than the smallest block networks exchange (/24, or /48 for IPv6)

The app checks the result again before it uses it. Only Python's standard library is needed.
"""
import csv
import datetime
import gzip
import io
import ipaddress
import re
import sys
import time
import urllib.error
import urllib.request

COUNTRIES = ["RU", "BY", "IR", "KP"]
REGISTRIES = ["ripencc", "apnic", "arin", "lacnic", "afrinic"]
SMALLEST = {4: 24, 6: 48}
GLOBAL = re.compile(
    r"akamai|alibaba|taobao|amazon|apple inc|arelion|at&t|british telecom|bunny|cdn77|cisco|citrix|cloudflare|cogent"
    r"|datacamp|deutsche telekom|digitalocean|edgio|edgecast|facebook|fastly|github|google|huawei|level 3|limelight|linode"
    r"|meta platforms|microsoft|netflix|ntt|oracle|orange|ovh|tata comm|telia|tencent|twitter|valve|verizon|vodafone"
    r"|zenlayer|zscaler", re.I)
# Networks of Russian companies that are registered in another country, so the registries do not show it. The owner has to
# match too: network numbers change hands, and then the rule must stop by itself.
ABROAD = {
    "41983": ("RU", "kaspersky"), "200107": ("RU", "kaspersky"),  # registered in Switzerland
    "216071": ("RU", "servers tech fzco"),  # VDSina, a host from Moscow: registered in Dubai, named VDSINA in the registry
}
# Never in a list. The same as in Core/Sources/RuzzhoundCore/ZoneFile.swift, which refuses a file that has one of them.
PROTECTED = {
    4: "0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24 192.0.2.0/24 "
       "192.168.0.0/16 198.18.0.0/15 198.51.100.0/24 203.0.113.0/24 224.0.0.0/3 1.1.1.0/24 8.8.8.0/24 9.9.9.0/24 17.0.0.0/8",
    6: "2001::/32 2001:db8::/32 2002::/16 2606:4700:4700::/48 2001:4860:4860::/48",
}


def download(url):
    request = urllib.request.Request(url, headers={"User-Agent": "Ruzzhound list builder"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=120) as answer:
                return answer.read()
        except urllib.error.HTTPError as error:
            if error.code == 404 or attempt == 3:
                raise
        except OSError:
            if attempt == 3:
                raise
        time.sleep(10 * (attempt + 1))


def db_ip(name):
    """This month's file, or last month's while the new one is not there yet."""
    today = datetime.date.today()
    for day in (today, today.replace(day=1) - datetime.timedelta(days=1)):
        try:
            data = download(f"https://download.db-ip.com/free/dbip-{name}-lite-{day:%Y-%m}.csv.gz")
        except urllib.error.HTTPError as error:
            if error.code != 404:
                raise
            continue
        return csv.reader(io.StringIO(gzip.decompress(data).decode()))
    raise SystemExit(f"DB-IP has no {name} file for this month or the last")


def merged(ranges):
    result = []
    for start, end in sorted(ranges):
        if result and start <= result[-1][1] + 1:
            result[-1][1] = max(result[-1][1], end)
        else:
            result.append([start, end])
    return result


def without(ranges, removed):
    """Both lists sorted and without overlaps."""
    result, first = [], 0
    for start, end in ranges:
        while first < len(removed) and removed[first][1] < start:
            first += 1
        index = first
        while index < len(removed) and removed[index][0] <= end:
            if removed[index][0] > start:
                result.append([start, removed[index][0] - 1])
            start = max(start, removed[index][1] + 1)
            index += 1
        if start <= end:
            result.append([start, end])
    return result


def number(text):
    return int(ipaddress.ip_address(text))


def family(text):
    return 6 if ":" in text else 4


def registered():
    """Address blocks registered in Ukraine, and the country of every network number."""
    blocks, networks = {4: [], 6: []}, {}
    for registry in REGISTRIES:
        text = download(f"https://ftp.ripe.net/pub/stats/{registry}/delegated-{registry}-extended-latest").decode()
        for line in text.splitlines():
            part = line.split("|")
            if len(part) < 7 or part[1] not in ("UA", *COUNTRIES):
                continue
            if part[2] == "asn":
                networks.update(dict.fromkeys(range(int(part[3]), int(part[3]) + int(part[4])), part[1]))
            elif part[1] == "UA" and part[2] in ("ipv4", "ipv6"):
                size = int(part[4]) if part[2] == "ipv4" else 1 << (128 - int(part[4]))
                blocks[family(part[3])].append([number(part[3]), number(part[3]) + size - 1])
    for path in ("ipblocks/data/aggregated", "ipv6/ipaddresses/aggregated"):
        for line in download(f"https://www.ipdeny.com/{path}/ua-aggregated.zone").decode().split():
            block = ipaddress.ip_network(line)
            blocks[block.version].append([int(block[0]), int(block[-1])])
        time.sleep(1)
    if sum(end - start + 1 for start, end in merged(blocks[4])) < 5_000_000 or list(networks.values()).count("UA") < 1000:
        raise SystemExit("the registries list too little for Ukraine, so nothing can be trusted")
    return blocks, networks


def main(output):
    ukrainian, networks = registered()
    allowed = {4: [], 6: []}
    found = {country: {4: [], 6: []} for country in COUNTRIES}
    for start, end, asn, owner in db_ip("asn"):
        country = networks.get(int(asn))
        home, name = ABROAD.get(asn, (None, ""))
        if home and name in owner.lower():
            country = home
        if country != "UA" and not GLOBAL.search(owner):
            allowed[family(start)].append([number(start), number(end)])
            if country:
                found[country][family(start)].append([number(start), number(end)])
    for start, end, country in db_ip("country"):
        if country == "UA":
            ukrainian[family(start)].append([number(start), number(end)])
        elif country in found:
            found[country][family(start)].append([number(start), number(end)])

    lines = [f"ruzzhound-database 1 {int(time.time())}"]
    for country in COUNTRIES:
        for version, address in ((4, ipaddress.IPv4Address), (6, ipaddress.IPv6Address)):
            protected = [[int(n[0]), int(n[-1])] for n in map(ipaddress.ip_network, PROTECTED[version].split())]
            whole = [[0, (1 << (32 if version == 4 else 128)) - 1]]
            kept = merged(found[country][version])
            for removed in (without(whole, merged(allowed[version])), ukrainian[version], protected):
                kept = without(kept, merged(removed))
            blocks = [
                block for start, end in kept for block in ipaddress.summarize_address_range(address(start), address(end))
                if block.prefixlen <= SMALLEST[version]]
            lines += [f"[{country} {version}]", *map(str, blocks)]
            total = sum(block.num_addresses for block in blocks)
            print(f"{country} IPv{version}: {len(blocks):,} blocks, {total:,} addresses" if version == 4 else f"{country} IPv6: {len(blocks):,} blocks")
            if (country, version) == ("RU", 4) and not 30_000_000 < total < 70_000_000:
                raise SystemExit("that cannot be right for Russia")
    lines.append("end")
    with open(output, "w") as file:
        file.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main(sys.argv[1])
