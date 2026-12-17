# How a site gets on the propaganda list

The list names sites in public, and the app, the Chrome extension and other people's blockers act on it. A wrong entry hurts somebody. So every site in [`data/propaganda.json`](../data/propaganda.json) follows these rules.

## The rules

1. **Somebody else named it.** A government, the EU or a known research team has to name the site, its network or the outlet in a public report. Our own opinion never counts, and neither do tips without a report.
2. **The proof is one click away.** Each group holds who named it, when, and a link.
3. **A person looked at it.** Old reports are full of names that now belong to somebody else. One is a parody that exposes the campaign, others went back to the real newspaper. The file keeps those under `never`, with the reason.
4. **Exact names only.** `news-pravda.com` and the names under it, never "everything with pravda". Ukrainska Pravda is a Ukrainian newspaper.
5. **Nothing under `.ua`, and Ukraine is never a target.**
6. **Nothing that people all over the world share**, such as Telegram, YouTube or a hosting company.

EU law names outlets, not addresses. We add the outlet's own address. RT has dozens more: they come from the public list of v2fly, and only those that use RT's name servers get in. Since April 2026 the EU's ban covers copies too (Regulation 833/2014, article 2f, paragraph 1a).

## Every Monday

An address can change hands. `scripts/make-propaganda.py` compares each site with the day somebody approved it: the date it was registered, its name servers, or for names without a public date the start of its internet address. If two lookup services report the same change, or the registry gives another date, it stays out of the published lists until somebody looks again. The run on GitHub shows a warning for each one. The published list remembers what was taken off, so a site never comes back by itself. A main outlet from the EU's list may change its servers: there the registration counts, or a change of both its servers and its network. One that has neither a public date nor a network of its own is judged by its servers.

## Adding a site

1. Find the public report. Add a group if its source is new.
2. Open the site and look at it. Parked, empty in a new way, or something else now? Leave it out.
3. `scripts/make-propaganda.py --approve <group> <site>` writes it down with today's fingerprint.
4. `scripts/make-propaganda.py site/lists` builds the lists. `scripts/refresh-lists.sh` copies them into the app and the extension before a release.
5. Open a pull request with the link to the report.

## Asking for a correction

Write an [issue on GitHub](https://github.com/lesly/ruzzhound/issues). We take a site off first when the claim makes sense, and check after that.

## The newspapers

[`data/publishers.json`](../data/publishers.json) holds real newspapers and their addresses, for the check "Is this really Le Monde?". `others` holds addresses that the name can appear on, but that belong to several names or to another paper: there the check says nothing. `shared` marks names that other papers have too, such as The Sun. `word` marks names that are ordinary words, such as Bild. Both need a second sign before Ruzzhound says anything by itself.
