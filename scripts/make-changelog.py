#!/usr/bin/env python3
"""Fills in the versions on site/changelog.html, from release-notes/ and the list of published releases.

    gh release list --limit 100 --json tagName,publishedAt > releases.json
    scripts/make-changelog.py releases.json

A version shows up once it is published, with the day it was published. Each file in release-notes/ starts with two
comments, which GitHub and the app do not show: <!-- title: ... --> and <!-- intro: ... -->.
leslygarreau.com reads this page: keep cl-entry, cl-pill and cl-intro, and one time and one h2 in each entry.
"""
import datetime
import html
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAGE = ROOT / "site/changelog.html"
START, END = "<!-- versions -->", "<!-- end of versions -->"

releases = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
entries = []
for release in sorted(releases, key=lambda item: item["publishedAt"], reverse=True):
    version = release["tagName"].removeprefix("v")
    notes = (ROOT / f"release-notes/{version}.md").read_text(encoding="utf-8")
    title, intro = (re.search(rf"<!-- {name}: (.+?) -->", notes) for name in ("title", "intro"))
    assert title and intro, f"release-notes/{version}.md needs a title and an intro"
    lines = [html.escape(line[2:].strip(), quote=False) for line in notes.splitlines() if line.startswith("- ")]
    day = datetime.date.fromisoformat(release["publishedAt"][:10])
    items = "\n".join(f"          <li>{line}</li>" for line in lines)
    entries.append(f"""      <article class="cl-entry" id="v{version}">
        <p class="cl-meta"><span class="cl-pill">{version}</span> <time datetime="{day}">{day.day} {day:%B %Y}</time></p>
        <h2>{html.escape(title[1], quote=False)}</h2>
        <p class="cl-intro">{html.escape(intro[1], quote=False)}</p>
        <ul>
{items}
        </ul>
      </article>""")
assert entries, "no releases"

page = PAGE.read_text(encoding="utf-8")
before, rest = page.split(START)
after = rest.split(END)[1]
PAGE.write_text(before + START + "\n" + "\n".join(entries) + "\n      " + END + after, encoding="utf-8")
print(f"{len(entries)} versions, newest {releases and entries[0].split('id=')[1].split('>')[0]}")
