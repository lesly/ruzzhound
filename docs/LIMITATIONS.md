# What Ruzzhound cannot see or block

Ruzzhound lowers the chance that your Mac talks to a blocked country. It cannot promise that your data never gets there.

## Country data

- The main list says where an address is registered, not where the server stands or who owns the service. The second list, from DB-IP, estimates where an address is used. Addresses of global services such as Amazon, Google and Cloudflare are left out of it on purpose, even when DB-IP places them in Russia.
- Blocking by site name only works when macOS knows the name. It knew the name for an app with Apple's networking, for curl and for Chrome when we tested. A program that looks up names by itself, such as a browser with its own secure DNS, may give only the address.
- A Russian service on a foreign network in another country, under a name like .com, is not blocked. A foreign service on a Russian address is.
- The lists can contain mistakes, and they change every day.
- **Ukraine is never a target.** Some networks in occupied Ukrainian territory are registered as Russian in the internet registries, so the source data lists them under Russia and they are blocked with it. This is how those networks are registered. Ruzzhound does not consider that territory Russian.
- North Korea has very few addresses: one registered IPv4 range, plus a few ranges in the second list.
- When you block a site by name while it is being used, a connection that is already open can finish.

## Traffic

- **VPNs.** The connection filter is designed to see a connection before the VPN on your Mac encrypts it. The packet filter sees only the encrypted tunnel. Each VPN still has to be tested: see [TESTING.md](TESTING.md).
- **Remote proxies and iCloud Private Relay.** Your Mac connects to the proxy, and the proxy connects to the final address. Ruzzhound sees only the proxy.
- **Local proxies and ad blockers** such as AdGuard can make the connection for the app. The log may then show their name instead of the app's.
- **Virtual machines and Docker.** Some of them send traffic in ways that only the packet filter can see, without an app name.
- **DNS.** Ruzzhound blocks connections, not name lookups. Looking up a Russian name through a non-Russian DNS server still works.
- **Incoming connections** are not the target. Replies to a blocked country are still stopped on the way out by the packet filter.
- **Startup.** There may be a short moment after a reboot before macOS starts the filter.
- **If the filter crashes,** traffic passes until macOS restarts it.

## Removing the app by hand

Use **Uninstall Ruzzhound** in Settings. If you drag the app to the Trash instead, the folder `/Library/Application Support/Ruzzhound` stays behind. The same happens if you switched the extension off in System Settings before you uninstalled.

## Several people on one Mac

The countries, the unblocked sites and today's numbers are the same for every account on the Mac. The log shows each person what their own apps tried, plus what macOS itself tried and packets without a known app.
