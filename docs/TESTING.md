# Test results

A test is marked as passed only if it was really run. Machine: MacBook with Apple M3, macOS 27.0.

The app was called GeoBlock when these tests were run. The filter code is the same.

## Unit tests

Run on 2026-12-17: **75 of 75 passed** (`cd Core && swift test`). They cover IPv4 and IPv6 matching, boundary addresses, overlapping ranges, malformed and dangerous lists, failed downloads, damaged database files, country changes, saved settings, packet parsing (including 20,000 random packets), reading site names (including the example packets of RFC 9001 and RFC 9369, and 15,000 damaged ones), blocked apps, the log limits and the protection state.

## Build

| Check | Result |
|---|---|
| Network filter capability granted by Apple (development) | Passed, 2026-12-15 |
| Universal build (Apple Silicon and Intel) | Passed, 2026-12-15 |
| App size under 15 MB | Passed: about 11 MB in 1.1.0. 1.0.5 was 14.4 MB |
| Developer ID signing and notarization | Passed, 2026-12-15: accepted by Apple and by Gatekeeper |

## On a real Mac

Run on 2026-12-15 with AdGuard for Mac and Tailscale active. `scripts/probe.sh` was run with protection on and paused. Only an answer from the other side counts as "reached".

| Test | Result |
|---|---|
| Block a direct IP connection (TCP 80 and 443, Russia; 443, Belarus) | Passed: no reply when on, reached when paused |
| Block UDP (port 53, Russia) | Passed |
| Block ping | Passed |
| Block IPv6 | Not run: the test network has no IPv6 |
| Block an already open connection | Passed on ports 80 and 853. Not provable on port 53 here: something on this Mac answers TCP DNS itself |
| Switch a country on and off | Passed |
| Pause and resume | Passed |
| Country list update from IPdeny | Passed |
| App upgrade replaces the running filter | Passed, protection active again |
| App update from the website (Check now) | Passed from build 109 to 110: app and filter replaced, protection active |
| Automatic app update | Not run: it needs a newer public version |
| Second list (1.0.2) | Passed: 6 of 6 addresses that only this list has were stopped. 159 everyday sites, Ukrainian ones included, are on no list |
| Blocking by site name (1.0.2) | Passed with kaspersky.com and presstv.ir, whose servers are on no list, from an app with Apple's networking, curl and Chrome. .ru, .su and .by names only in unit tests: the DNS server of this Mac does not resolve them |
| Unblock and Block again (1.0.2) | Passed for a site blocked by name and for one blocked by address. An open connection to an unblocked site survives a change of another setting, and is cut by Block again when its address is in a list |
| Reporting an app (1.0.3) | Passed from a debug build to the real receiver: two reports arrived as one total, with no address or time stored. The window in the released app was not clicked through yet |
| What can be reported (1.0.3) | Passed with 10 installed apps: Safari, Dia, Calculator and Xcode were refused, Mac App Store and Developer ID apps were read correctly |
| 1.0.4 over 1.0.3 | Passed, 2026-12-16, build 145: filter replaced within 4 seconds, protection active, choices and history kept, `scripts/probe.sh` blocked everything in Russia and Belarus and reached the rest |
| Clicking a warning opens the menu (1.0.4) | Passed in a debug build with a simulated click |
| Log for each account (1.0.4) | Own rows still show. Not run with a second account on the same Mac |
| Log open while new blocks come in (1.0.5) | Failed in 1.0.2 to 1.0.4: the app closed, the filter went on. Fixed, then passed 3 of 3 times in a debug build with `--debug-live-log`: 400 to 450 rows, scrolled, closed and opened again |
| Uninstall cancelled at the password question (1.0.4) | Not run |
| Warning when the filter is already broken at login (1.0.4) | Not run |
| Setup with old lists (1.0.4) | Not run |
| Reading the site name at the start of a connection, TCP and QUIC (1.1) | Passed, 2026-12-16, build 161. Connected by address, so macOS had no name: the same Kaspersky server gave no answer under its own name and answered under a neutral one, with TLS and without encryption. 1.0.5 let both through. With QUIC two listed names got no answer from 1.1.1.1 and two neutral names did. Encrypted Client Hello was not tested |
| Chrome (1.1) | Passed: kaspersky.com, kaspersky.co.uk, yandex.com.tr and rt.com blocked, Wikipedia, ukr.net and a QUIC test site opened. Not proven that secure DNS was in use |
| 1.1.0 over 1.0.5 | Passed, build 161: filter replaced within 4 seconds, protection active, choices kept, `scripts/probe.sh` as before. 24 to 52 MB a second in three 50 MB downloads |
| Blocking an app and allowing it again (1.1) | Passed with a test browser: no site opened, a page on the Mac itself did, another app was not affected, and it worked again after Allow. Calculator and Ruzzhound itself were refused. Done with a test command, not with the button |
| New connection log (1.1) | Passed 3 of 3 rounds of `--debug-live-log` in a debug build: more than 400 rows, scrolled, closed and opened again while rows came in. Tabs, search and buttons not clicked yet |
| Check my Mac (1.1) | Passed in a debug build: 94 apps in 81 seconds, nothing found, no false alarm. Not run on a Mac that has such an app |
| Normal internet (Ukraine, Apple, Cloudflare) and the router | Passed |
| After reboot | Not run |
| After sleep and wake | Not run |
| After a Wi-Fi change | Not run |
| Filter process quits | Passed: macOS restarted it within 3 seconds, nothing was exchanged with the test address afterwards. A real crash was not tested |
| First launch guide, both macOS permissions | Passed with a real user, after which the guide was improved. The 1.0.1 flow passed from a clean install of the signed build 109, filmed: about 30 seconds |
| Menu opens by itself when setup ends (1.0.1) | Passed in the same film |
| First block after installing is announced | Failed in build 109, fixed, then passed in a debug build |
| Guide stays clear of System Settings | Passed on a 1710 point wide screen: no overlap |
| Another filter that stops our self test first (the old GeoBlock build) | Passed: protection active, because the filter sees other connections |
| Uninstall | Passed: app, filter, data and settings gone |
| Tailscale | Passed: devices reachable |
| Tailscale MagicDNS | Inconclusive, see the notes |
| Tailscale exit node | Not run |
| AdGuard for Mac | Passed: its network extension was on during every test above. Its settings were not tested one by one |
| Other VPNs | Not run |
| iCloud Private Relay | Not run |
| AirDrop and local devices | Not run |
| Docker and virtual machines | Not run |
| Memory | About 24 MB: app 16 MB, filter 8 MB (up to 15 MB during downloads) |
| Idle CPU | Filter about 0.8% of one core with normal background traffic, app under 0.1% |
| Speed | 50 MB downloads: 224 to 305 Mbit/s on, 250 to 296 Mbit/s paused. Time to connect 33 ms on, 32 ms paused |
| Intel Mac, macOS 13 to 26 | Not run |

## Notes

- A dropped connection can look open to an app for a moment. In 68 attempts on blocked addresses some reported "connected" after 0.6 to 37 ms, while a real round trip to those servers takes at least 75 ms. No data was exchanged in any of them.
- The packet filter caught the first packet of some connections before the connection filter had decided. This is why both filters are used.
- MagicDNS: the full device name was checked against Tailscale's DNS server with protection on and paused. It did not answer in either case, so Ruzzhound is not the cause, but this does not show that MagicDNS works. To be repeated.

## Propaganda sites (1.2)

Run on 2026-12-17.

| Test | Result |
|---|---|
| The switch in the app, against the real filter (signed test build 170) | Passed, 2026-12-17. 10 listed sites from 3 groups and one subdomain opened with the switch off and stopped with it on. `www.lemonde.fr`, `www.pravda.com.ua`, Wikipedia and Apple stayed open |
| Unblock one listed site, and block it again | Passed, 2026-12-17 |
| The switch with every country turned off | Passed, 2026-12-17. Listed sites stopped, a Russian address opened |
| A listed site in Chrome, over HTTP/3 and over plain HTTP | Passed, 2026-12-17 |
| The log names the network | Passed, 2026-12-17 |
| List updates from ruzzhound.com | Passed, 2026-12-17. Versions 1.0.2 to 1.1.0 fail here: they refuse the redirect from the old address (seen with 1.1.0, the others by reading their code) |
| An update from the released 1.1.0 to the final 1.2.0 (build 210): the filter starts by itself | Passed, 2026-12-17. The app was replaced by hand, then opened. Protection was active within seconds, a Russian site stopped |
| An update through the app's own updater, from 1.2.0 to 1.2.1 | Passed, 2026-12-17. Found, installed and opened again within 15 seconds. The filter passed its self test 8 seconds after the start, a Russian site stopped. Not known: whether the check was started by hand |
| A new version shows in the menu (1.2.1) | Drawn with an invented version only. Not run with a real update yet |
| A browser that hides the name of a Pravda site (Encrypted Client Hello) | Not confirmed. The sites offer it, but the test browser did not use it |
| The weekly check of every site in the list | Passed: 256 of 256 as approved the same day |
| What takes a site off (`python3 scripts/test_propaganda.py`) | Passed, 2026-12-17. The first run on GitHub took five good sites off, the rules changed after that |

## Chrome extension 1.0.0

Run on 2026-12-17 with Chrome 159, without a window, on test pages under the real addresses.

| Test | Result |
|---|---|
| Unit tests (`node --test chrome/tests/*.mjs`) | 9 of 9 passed |
| Labels in a chat that adds its text bit by bit. Ukrainska Pravda and AP stay without one | Passed |
| A click on a label shows the proof and does not open the link | Passed |
| A text that somebody writes stays as it is | Passed |
| The notice in the plain editor of Wikipedia | Passed on a copy of the page |
| A copy of a newspaper, the page in between, and "Open it anyway" | Passed, with the permission already given |
| Chrome's own question for "every website" | Not run: it needs a window |
| The real Claude, Copilot, You.com, Google, Bing, DuckDuckGo and the visual editor of Wikipedia | Not run yet |

## Link checker

| Test | Result |
|---|---|
| A file and a pasted text, also with an address inside a Google link | Passed, 2026-12-17 |
| The French Wikipedia | Passed, 2026-12-17: 12 links in 11 articles |
