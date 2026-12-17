#!/usr/bin/env python3
"""Checks the reviewed propaganda sites and builds the lists that the app, the extension and other blockers use.

    scripts/make-propaganda.py <output folder> [<previous propaganda.json>]
    scripts/make-propaganda.py --from <propaganda.json> <output folder>
    scripts/make-propaganda.py --approve <group> <site> [<site> ...]

data/propaganda.json holds every site that a person looked at, with who named it in public. Nothing gets in by itself.
An address can change hands: somebody may buy a name that a campaign gave up, or the real newspaper may win it back. So
each site is stored with a fingerprint from the day it was approved, and the website workflow compares it every Monday:

- "registered": the day the name was registered. A later day means a new owner.
- "servers": its name servers. A change often means a new owner, so somebody has to look again.
- "network": for names without a public registration date, the start of its address. Not for sites behind Cloudflare: it
  gives out other addresses in each part of the world, but its name servers belong to one customer.
- "approved": when somebody looked at it.

Groups that are not "strict" hold well-known outlets, which may change their servers. Without a registration date, such a
site goes when its servers and its network both changed.

What takes a site off, because one odd answer proves nothing:

- two lookup services report the same change, or
- the registry gives another date of registration. It is the authority for that, and a date is no accident, or
- the registry does not know the name any more, and a lookup service does not find it either.

A site that no longer matches, or no longer exists, stays out of the lists until somebody approves it again: the published
propaganda.json remembers it under "left_out". When a check gets no answer, a site that was in stays in. --approve writes today's fingerprint. Look at the site first. --from writes the
files of an earlier list again, without a check.

Only Python's standard library is needed.
"""
import ipaddress
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parent.parent
DATA = ROOT / "data/propaganda.json"
RESOLVERS = ("https://dns.google/resolve", "https://cloudflare-dns.com/dns-query")
SILENT = object()
GONE, MOVED, SERVERS = "does not exist any more", "moved to another network", "has other name servers"
# https://www.cloudflare.com/ips-v4, checked on 2026-12-17. The addresses of sites behind Cloudflare.
CLOUDFLARE = [ipaddress.ip_network(block) for block in (
    "173.245.48.0/20", "103.21.244.0/22", "103.22.200.0/22", "103.31.4.0/22", "141.101.64.0/18", "108.162.192.0/18",
    "190.93.240.0/20", "188.114.96.0/20", "197.234.240.0/22", "198.41.128.0/17", "162.158.0.0/15", "104.16.0.0/13",
    "104.24.0.0/14", "172.64.0.0/13", "131.0.72.0/22",
)]
SITE = re.compile(r"(?=.{4,253}$)(?!-)[a-z0-9-]{1,63}(?<!-)(\.(?!-)[a-z0-9-]{1,63}(?<!-))+")
AGENT = {"User-Agent": "Ruzzhound list builder"}


class NoAnswer(Exception):
    pass


def get(url, accept="application/json"):
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={**AGENT, "Accept": accept}), timeout=20) as answer:
                return json.load(answer)
        except urllib.error.HTTPError as error:
            if error.code == 404:
                return None
        except (OSError, ValueError):
            pass
        time.sleep(3 * (attempt + 1))
    raise NoAnswer(url)


def lookup(site, kind, resolver=RESOLVERS[0]):
    """The answers, or None when the name does not exist."""
    answer = get(f"{resolver}?name={site}&type={kind}", "application/dns-json")
    if answer is None or answer["Status"] not in (0, 3):
        raise NoAnswer(site)
    if answer["Status"] == 3:
        return None
    number = {"A": 1, "NS": 2}[kind]
    return sorted(row["data"].rstrip(".").lower() for row in answer.get("Answer", []) if row["type"] == number)


def registries():
    services = get("https://data.iana.org/rdap/dns.json")["services"]
    return {ending: urls[0].rstrip("/") for endings, urls in services for ending in endings}


def registered(site, registry):
    """The day of registration. None when the registry does not publish it, "" when nobody has the name now."""
    server = registry.get(site.rsplit(".", 1)[1])
    if not server:
        return None
    answer = get(f"{server}/domain/{site}", "application/rdap+json")
    if answer is None:
        return ""
    return next((event["eventDate"][:10] for event in answer.get("events", []) if event["eventAction"] == "registration"), None)


def fingerprint(site, registry):
    addresses, servers = lookup(site, "A"), lookup(site, "NS")
    day = registered(site, registry)
    found = {"approved": time.strftime("%Y-%m-%dT%H:%MZ", time.gmtime())} | ({"registered": day} if day else {}) | {"servers": servers}
    if not day and addresses and not any(ipaddress.ip_address(addresses[0]) in block for block in CLOUDFLARE):
        found["network"] = ".".join(addresses[0].split(".")[:2]) + "."
    return found


def changes(site, known, strict, resolver):
    """What one lookup service says is different from the day of approval. Each of its answers counts by itself."""
    addresses, servers = ask(lookup, site, "A", resolver), ask(lookup, site, "NS", resolver)
    if addresses is not SILENT and not addresses:
        return {GONE}
    has_moved = addresses is not SILENT and "network" in known and not any(
        address.startswith(known["network"]) for address in addresses)
    has_other_servers = servers is not SILENT and servers != known["servers"]
    if strict:
        return {reason for reason, is_true in ((MOVED, has_moved), (SERVERS, has_other_servers)) if is_true}
    # A well-known outlet may change one of the two. Without a date and a network, its name servers are all there is.
    if has_other_servers and (has_moved or not ("registered" in known or "network" in known)):
        return {SERVERS}
    return set()


def ask(question, *values):
    """SILENT when nobody answers: that says nothing about the site."""
    try:
        return question(*values)
    except NoAnswer as error:
        print(f"::notice::no answer from {error}")
        return SILENT


def problem(site, known, strict, registry, left_out):
    """Why the site has to stay out, or None. See "What takes a site off" at the top."""
    earlier = left_out.get(site)
    if earlier and earlier["approved"] == known["approved"]:
        return earlier["reason"]
    seen = [changes(site, known, strict, resolver) for resolver in RESOLVERS]
    agreed = seen[0] & seen[1]
    if agreed:
        return sorted(agreed)[0]
    if "registered" not in known:
        return None
    day = ask(registered, site, registry)
    if day is SILENT or day is None:
        return None
    if day and day != known["registered"]:
        return f"was registered again on {day}"
    # The registry does not know the name: that needs a second voice, because the address may still work.
    return "is not registered any more" if day == "" and any(GONE in reasons for reasons in seen) else None


def check(data):
    """The shape of the file, and the promises in docs/PROPAGANDA-LIST.md."""
    for key, group in data["groups"].items():
        for field in ("name", "code", "about", "by", "on", "proof", "strict", "sites"):
            if field not in group:
                raise SystemExit(f"{key} has no {field}")
        if not group["proof"].startswith("https://") or not re.fullmatch(r"\d{4}-\d\d-\d\d", group["on"]):
            raise SystemExit(f"{key}: the proof or its date is wrong")
        for site in group["sites"]:
            # Ukraine is never a target.
            if not SITE.fullmatch(site) or site.endswith(".ua") or site in data["never"]:
                raise SystemExit(f"{site} must not be on the list")
    sites = [site for group in data["groups"].values() for site in group["sites"]]
    if len(sites) != len(set(sites)):
        raise SystemExit("a site is in two groups")


def build(folder, previous=None):
    data = json.loads(DATA.read_text())
    check(data)
    registry = registries()
    earlier = json.loads(pathlib.Path(previous).read_text()) if previous else {"groups": {}}
    groups, left_out = {}, {}
    for key, group in data["groups"].items():
        with ThreadPoolExecutor(8) as pool:
            problems = list(pool.map(lambda item: problem(*item, group["strict"], registry, earlier.get("left_out", {})), group["sites"].items()))
        good = sorted(site for site, reason in zip(group["sites"], problems) if not reason)
        for site, reason in zip(group["sites"], problems):
            if reason:
                left_out[site] = {"reason": reason, "approved": group["sites"][site]["approved"]}
                print(f"::warning::{site} {reason}, left out")
        if good:
            groups[key] = {field: group[field] for field in ("name", "code", "about", "by", "on", "proof")} | {"sites": good}
        print(f"{group['name']}: {len(good)} of {len(group['sites'])} sites")
    total = sum(len(group["sites"]) for group in groups.values())
    before = sum(len(group["sites"]) for group in earlier["groups"].values())
    if total < 20 or total * 2 < before:
        raise SystemExit(f"{total} sites, {before} before, {len(left_out)} left out: look at it before it goes online")
    write(pathlib.Path(folder), groups, left_out, int(time.time()))


def write(folder, groups, left_out, now):
    folder.mkdir(parents=True, exist_ok=True)
    sites = sorted({site for group in groups.values() for site in group["sites"]})
    day = time.strftime("%Y-%m-%d", time.gmtime(now))
    credit = sorted({f"{group['by']}, {group['on']}: {group['proof']}" for group in groups.values()})
    # The extension and the link checker.
    (folder / "propaganda.json").write_text(json.dumps({"version": 1, "updated": now, "groups": groups, "left_out": left_out}, ensure_ascii=False, indent=1) + "\n")
    # The app, see Core/Sources/RuzzhoundCore/PropagandaSites.swift.
    lines = [f"ruzzhound-propaganda 1 {now}", *(f"# {line}" for line in credit)]
    for group in groups.values():
        lines += [f"[{group['name']}]", *group["sites"]]
    (folder / "propaganda.txt").write_text("\n".join([*lines, "end"]) + "\n")
    # uBlock Origin, AdGuard, AdGuard Home and Pi-hole read this one.
    lines = [
        "! Title: Ruzzhound: Russian propaganda sites", f"! Last modified: {day}", "! Expires: 2 days",
        "! Homepage: https://ruzzhound.com/propaganda.html",
        "! Only sites that a government, the EU or a known research team named in public. Sources:", *(f"! {line}" for line in credit),
        *(f"||{site}^" for site in sites),
    ]
    (folder / "propaganda-adblock.txt").write_text("\n".join(lines) + "\n")
    # One name on a line, for everything else.
    (folder / "propaganda-domains.txt").write_text("\n".join([f"# Ruzzhound, {day}", *(f"# {line}" for line in credit), *sites]) + "\n")


def approve(key, sites):
    data = json.loads(DATA.read_text())
    registry = registries()
    for site in sites:
        data["groups"][key]["sites"][site] = fingerprint(site, registry)
    group = data["groups"][key]
    group["sites"] = dict(sorted(group["sites"].items()))
    check(data)
    text = json.dumps(data, ensure_ascii=False, indent=1)
    # One site on a line, so a change is easy to read.
    text = re.sub(r'\{\s*("(?:approved|registered|servers|network)"[^{}]*)\}', lambda m: "{" + re.sub(r"\s+", " ", m[1]).strip() + "}", text)
    text = text.replace('[ "', '["').replace('" ]', '"]')
    DATA.write_text(text + "\n")


if __name__ == "__main__":
    if sys.argv[1] == "--approve":
        approve(sys.argv[2], sys.argv[3:])
    elif sys.argv[1] == "--from":
        earlier = json.loads(pathlib.Path(sys.argv[2]).read_text())
        write(pathlib.Path(sys.argv[3]), earlier["groups"], earlier.get("left_out", {}), earlier["updated"])
    else:
        build(*sys.argv[1:])
