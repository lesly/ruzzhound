# How Ruzzhound works

## Two parts

**Ruzzhound.app** is the menu bar interface. It installs the filter, shows its state and changes settings. It does no filtering.

**The system extension** (`com.leslygarreau.ruzzhound.filter`) does the filtering. macOS runs it as root, starts it after a reboot and keeps it running when the app is closed. It also downloads the lists and keeps the log.

Both use **Core**, a small Swift package with the matching, list checks, updates and log. The unit tests are there.

## Two filters

| | Connection filter | Packet filter |
|---|---|---|
| Apple API | `NEFilterDataProvider` | `NEFilterPacketProvider` |
| Sees | Each new outgoing connection, with the app's name | Each outgoing packet on the network interface |
| Role | Main filter | Connections that were already open, and other protocols such as ping |
| Log label | Connection | Packet |

The packet filter reads only the destination address, protocol and port. The connection filter also looks at the site name, see below. Neither keeps anything else, and after the name is found the filter sees nothing more of the connection.

## Matching

Each country has a sorted table of IPv4 ranges and one of IPv6 ranges. A lookup is a binary search: about 13 steps for Russia's 8,664 IPv4 ranges. No network request is made to decide about a connection. IPv4 addresses wrapped in IPv6 (`::ffff:0:0/96` and `64:ff9b::/96`) are unwrapped first.

## Country lists

The app ships with a set of lists, so it protects before the first download. The extension then updates them every 24 hours over HTTPS, and once an hour while updates fail.

There are two sources:

- **IPdeny** says where an address block is registered. This is the main list. Nothing works without it.
- **DB-IP Lite** says where a block is used and who runs it, so it also knows Russian hosts in blocks registered elsewhere, and networks registered in Russia that run servers in other countries. `scripts/make-extra-lists.py` turns it into one small file on Ruzzhound's website every week. It leaves out everything that any source calls Ukrainian, networks without a known owner, global services such as Amazon and Cloudflare, and blocks smaller than /24. A few networks of Russian companies that are registered in another country are named in the script, each with the owner it must still have. The list only adds addresses, and either source can fail without holding back the other.

Each country from IPdeny stands alone too: when one file is refused, that country keeps its old list and the others get their new one. The date of the lists only moves when every country the user blocks is fresh.

A file is refused, and the old list stays, when it:

- is missing, empty or has one line that is not a valid range,
- contains a local, reserved or multicast range, or a range that is far too large,
- contains a few addresses that must always work, such as 1.1.1.1 or Apple's network,
- covers less than half of what the previous list did.

The new database is written to a temporary file and renamed into place, so a crash leaves either the old one or the new one.

## Site names

When the address is not in a list, the connection filter looks at the name of the site. macOS gives it for apps with Apple's networking. For other web connections (ports 443, 80, 8443 and 8080) the filter asks macOS for the first bytes the app sends, which wait on the Mac until the filter has answered. `ServerName.swift` finds the name in them: in the TLS hello, in the `Host` line of a web request that is not encrypted, or in the first QUIC packets, whose key is public (RFC 9001, section 5.2). Then the filter lets go of the connection and sees nothing more of it. By that time the other side has seen that a connection was opened, but got nothing from the app.

`SiteNames.swift` knows the endings of each country. `sites.txt` has the sites of companies from those countries under other endings. `scripts/make-sites.py` builds it every Monday from the public lists of [v2fly/domain-list-community](https://github.com/v2fly/domain-list-community), for the companies named in the script. Disputed companies, everyday services and everything under `.ua` stay out. The filter checks the file like the address lists, and refuses one that lost more than half of its sites.

The packet filter sees no names. The user can turn this off in Settings.

## Propaganda sites

Off until the user turns it on. `PropagandaSites.swift` reads `propaganda.txt`, which has the same strict format as `sites.txt`, with the name of a network instead of a country. A connection that no country stops is compared with it, by name only. The log then shows the network. The file is made from `data/propaganda.json`, which people review: [PROPAGANDA-LIST.md](PROPAGANDA-LIST.md).

The Chrome extension in [`chrome/`](../chrome/README.md) and the link checker on the website use the same list. They share `chrome/core.js`, and neither talks to the app.

## Blocked apps

The user can block an app as a whole, from the log or from Check my Mac. The choice is stored with the countries. An app is recognized by its maker's team and its identifier, or by its path when it is not signed. New connections to anything but the Mac itself are dropped. One that was already open can finish, because the packet filter knows no apps. Parts of macOS and Ruzzhound itself cannot be blocked.

**Check my Mac** (`MacCheck.swift`) runs in the app, not in the filter. It reads the installed apps for the marks of five Russian trackers and the names of Russian makers, and looks for the certificate of the Russian state among the trusted ones. It sends and stores nothing.

## Unblocked sites

The user can let a site or an address through from the log. That choice is stored with the countries, in the root-owned folder, and goes for every app. A name includes the names under it. The connection filter checks it first and passes the address on to the packet filter. "Block again" stops new connections at once. It also cuts open ones when the address is in a list. When only the name was the reason, a connection that is already open can finish, because other sites may share its address. "Block again" on a name also removes the site above it, if that is what let it through.

## Reporting an app

"Report" in the log sends one small message, after the user has seen it: the app's name, identifier, developer and team, and the country. `AppReport.swift` has no field for anything else. The app reads those facts from the reported app's signature, so a renamed app cannot pass for another one. Browsers and mail apps cannot be reported, because they open what the user picks, and neither can apps from Apple.

`server/reports.py` receives it and adds one to a total for the month. It writes no log and no IP address. Its limits and the empty read side are in the file itself. The network filter has no part in this: it never sends anything.

How a report becomes an entry on the website: [APP-LIST.md](APP-LIST.md).

## When does it say "Protection active"?

Only when all of this is true:

1. macOS reports the extension as installed and the filter as enabled.
2. The extension answers and says its connection filter is running.
3. In the last 15 minutes the filter caught the self test or judged another connection. For the self test, the app opens a connection to `192.0.2.77`, an address reserved for documentation that leads nowhere. Another firewall can stop that test before it reaches Ruzzhound, so any other connection the filter has judged counts as proof too.
4. At least one country is selected and valid lists are loaded.

## Security

- Settings, lists and log are in `/Library/Application Support/Ruzzhound`, owned by root and unreadable to other users.
- The app and the extension talk over XPC. Each side requires the other to be signed by the same team with the expected identifier.
- The app can only ask for status, log, the choice of countries, unblocked sites and blocked apps, an update, clearing the log, and erasing Ruzzhound's own data. There is no command that takes a path, a URL or a shell argument.

## Fail open

If the extension stops or crashes, macOS lets traffic through until it restarts. Ruzzhound does not cut the internet when it fails. The menu bar icon changes, and a notification appears when the app is running.

Pausing switches off Ruzzhound's own filter in macOS. Other apps' filters and VPNs are never changed.
