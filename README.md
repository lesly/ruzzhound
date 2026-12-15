<p align="center"><img src="App/Assets.xcassets/AppIcon.appiconset/icon_128@2x.png" width="128" alt="Ruzzhound icon: a small dog in a harness on a shield with the Ukrainian colours, stopping an arrow on its way to a globe"></p>

# Ruzzhound

A free, open source Mac app that sniffs out connections to Russia and blocks them.

Many apps talk to servers you never hear about. Ruzzhound checks where each connection goes. If the address belongs to Russia, the connection is stopped, and you can see which app tried.

Belarus is blocked from the start too. Iran and North Korea are optional. Ruzzhound lives in your menu bar, and protection keeps running when you close it.

**Status: in development.** There is no signed download yet, so for now you have to build it yourself. [docs/TESTING.md](docs/TESTING.md) lists what has been tested.

## What it does

- Watches every app on your Mac, background tools included.
- Covers IPv4 and IPv6, TCP and UDP (so also HTTP/3), and ping.
- Cuts connections that were already open when you turn it on.
- Updates its country lists once a day. If an update fails, the last good lists stay in use.
- Shows which app was blocked, with its icon. It can also notify you.
- Keeps a log of what it blocked, on your Mac only, for 7 days.
- Says "Protection active" only after the filter has proved that it sees your connections.

Ukraine is never blocked.

## What it cannot do

Ruzzhound knows which country an IP address is registered in. It does not know who owns a service. A Russian service hosted in Germany is not blocked, and traffic that goes through a remote proxy can get past it. The full list is in [docs/LIMITATIONS.md](docs/LIMITATIONS.md).

## Privacy

No account, no analytics, no tracking. Ruzzhound contacts two servers, each once a day: `www.ipdeny.com` for the country lists, and `github.com` to see if there is a new version. They see your IP address, as any website does. Ruzzhound never reads the content of your traffic.

## Install

You need macOS 13 or newer.

1. Drag Ruzzhound to your Applications folder and open it.
2. Follow the short guide. Your Mac asks for permission twice, and Ruzzhound shows you exactly where to click.

To remove it, open Settings in Ruzzhound and click **Uninstall Ruzzhound**.

## Build it yourself

See [docs/BUILDING.md](docs/BUILDING.md). How it works inside: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## License

The code is under the [MIT License](LICENSE). The country lists come from IPdeny and have their own terms: see [NOTICES.md](NOTICES.md). Powered by IPDENY.COM IP database.
