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

Both read only the destination address, protocol and port. Neither reads content.

## Matching

Each country has a sorted table of IPv4 ranges and one of IPv6 ranges. A lookup is a binary search: about 13 steps for Russia's 8,664 IPv4 ranges. No network request is made to decide about a connection. IPv4 addresses wrapped in IPv6 (`::ffff:0:0/96` and `64:ff9b::/96`) are unwrapped first.

## Country lists

The app ships with a set of lists, so it protects before the first download. The extension then updates them every 24 hours over HTTPS, and once an hour while updates fail.

There are two sources:

- **IPdeny** says where an address block is registered. This is the main list. Nothing works without it.
- **DB-IP Lite** says where a block is used and who runs it, so it also knows Russian hosts in blocks registered elsewhere, and networks registered in Russia that run servers in other countries. `scripts/make-extra-lists.py` turns it into one small file on Ruzzhound's website every week. It leaves out everything that any source calls Ukrainian, networks without a known owner, global services such as Amazon and Cloudflare, and blocks smaller than /24. The list only adds addresses, and either source can fail without holding back the other.

An update of a source is refused as a whole, and its old list stays, when any file:

- is missing, empty or has one line that is not a valid range,
- contains a local, reserved or multicast range, or a range that is far too large,
- contains a few addresses that must always work, such as 1.1.1.1 or Apple's network,
- covers less than half of what the previous list did.

The new database is written to a temporary file and renamed into place, so a crash leaves either the old one or the new one.

## Site names

When the address is not in a list, the connection filter looks at the name the app asked for, if macOS knows it. `SiteNames.swift` has the endings of each country and a short list of Russian services with another ending. The filter never reads name lookups or traffic to find a name. The packet filter sees no names. The user can turn this off in Settings.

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
- The app can only ask for status, log, the choice of countries and unblocked sites, an update, clearing the log, and erasing Ruzzhound's own data. There is no command that takes a path, a URL or a shell argument.

## Fail open

If the extension stops or crashes, macOS lets traffic through until it restarts. Ruzzhound does not cut the internet when it fails. The menu bar icon changes, and a notification appears when the app is running.

Pausing switches off Ruzzhound's own filter in macOS. Other apps' filters and VPNs are never changed.
