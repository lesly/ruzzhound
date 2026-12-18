<p align="center"><img src="App/Assets.xcassets/AppIcon.appiconset/icon_128@2x.png" width="128" alt="Ruzzhound icon: a small dog in a harness with a Ukrainian flag bites through a glowing cable, on blue"></p>

<h1 align="center">Ruzzhound</h1>

<p align="center">A free, open source Mac app that sniffs out connections to Russia and blocks them.<br>Plus a Chrome extension that labels links to Russian propaganda sites.</p>

<p align="center">
  <a href="https://github.com/lesly/ruzzhound/releases/latest/download/Ruzzhound.dmg"><b>Download for Mac</b></a> ·
  <a href="#ruzzhound-for-chrome">Chrome extension</a> ·
  <a href="https://ruzzhound.com/">Website</a> ·
  <a href="docs/TESTING.md">What was tested</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/assets/popover-dark.png">
    <img src="site/assets/popover.png" width="320" alt="The Ruzzhound menu: protection is active, Russia and Belarus are blocked">
  </picture>
</p>

Many apps talk to servers you never hear about. Ruzzhound checks where each connection goes. If the address belongs to Russia, the connection is stopped, and you can see which app tried.

Belarus is blocked from the start too. Iran and North Korea are optional. Ruzzhound lives in your menu bar, and protection keeps running when you close it.

![The connection log: blocked apps, the site they tried to reach, the country, and whether anything was sent](site/assets/log.png)

*The apps and sites in these pictures are made up.*

## Ruzzhound for Chrome

Puts a red label on links to documented Russian propaganda sites, so you see it before you click. It works in Wikipedia, search results and AI chats, and on any other page when you click the dog. The app guards your Mac, the extension guards what you read.

[![A made-up AI chat: two links have a red label, and a card shows who named the site](design/chrome-store/screenshot-1-links.png)](chrome/README.md)

- Every label shows who named the site, with a link to the report.
- Tells you when a page calls itself a well-known newspaper but has another address.
- Can warn you before a listed site opens. Off until you turn it on.
- Reads links in your browser only, and sends them nowhere.

It does not judge if a story is true, and a page without a label is not proven to be fine.

<a href="https://chromewebstore.google.com/detail/ruzzhound-spot-russian-pr/bjggecedohlbinmpcakgfkicadkcplng"><img src="site/assets/chrome-web-store.png" width="206" alt="Available in the Chrome Web Store"></a>

It is free. The code is in [`chrome/`](chrome), and you can also [try it from the source](chrome/README.md#try-it-from-the-source).

## What the Mac app does

- Watches every app on your Mac, background tools included.
- Covers IPv4 and IPv6, TCP and UDP (so also HTTP/3), and ping.
- Cuts connections that were already open when you turn it on.
- Recognizes a country in four ways: where an address is registered, where it is used, who runs its network, and the name of the site (such as `.ru`, or one of more than 500 sites of Russian companies). The last one can be turned off.
- Can also block documented propaganda sites, such as the Pravda network and copies of real newspapers, wherever they are hosted. Off until you turn it on.
- Updates its lists once a day. If an update fails, the last good lists stay in use.
- Can install new versions of itself, if you turn that on.
- Shows which app was blocked, the site it tried to reach, and whether it was sending something. It judges that by the size of the data.
- Can block an app as a whole, whatever country it connects to.
- Can check your installed apps for Russian makers and Russian tracking code, on your Mac only.
- Can notify you when an app is blocked, at most once an hour for each app.
- Keeps a log of what it blocked, on your Mac only, for 7 days. Click an app there to find it in Finder, or unblock a site you need.
- Lets you report a blocked app, if you want to. You see what is sent first, and nothing is ever sent by itself. Apps that we could confirm go on the [app list](https://ruzzhound.com/apps.html).
- Says "Protection active" only after the filter has proved that it sees your connections.

Ukraine is never a target. Some networks in its occupied part are registered as Russian, so those are blocked too.

## What it cannot do

The Mac app cannot know every Russian service. One that runs on a foreign network, under a name that is not on the list, is not blocked, and traffic that goes through a remote proxy can get past it. The full list is in [docs/LIMITATIONS.md](docs/LIMITATIONS.md).

## Against propaganda

- [Ruzzhound for Chrome](#ruzzhound-for-chrome) labels links to documented propaganda sites while you read.
- The [link checker](https://ruzzhound.com/propaganda.html) finds such links on your own website or in Wikipedia.
- The same page has the list for uBlock Origin, AdGuard and Pi-hole.
- Nobody is on the list because of our opinion: [the rules](docs/PROPAGANDA-LIST.md).

## Privacy

No account, no analytics, no tracking. Ruzzhound contacts three servers, each once a day: `www.ipdeny.com` and `ruzzhound.com` for the lists, and `github.com` to see if there is a new version. While a list cannot be updated, it tries again about once an hour. Versions 1.0.2 to 1.1.0 ask `lesly.github.io`, the old address of the website, and get no new lists from there since 17 December 2026: please update. They see your IP address, as any website does. A fourth server gets a message only when you report an app. Ruzzhound looks only for the site name at the start of a connection, and keeps nothing else of it.

## Install

You need macOS 13 or newer.

1. [Download Ruzzhound](https://github.com/lesly/ruzzhound/releases/latest/download/Ruzzhound.dmg), open the file and drag Ruzzhound into Applications.
2. Open it and follow the short guide. Your Mac asks for permission twice, and Ruzzhound shows you exactly where to click.

| | | |
|---|---|---|
| ![Meet Ruzzhound](site/assets/step1.png) | ![Turn on the switch](site/assets/step2.png) | ![You are protected](site/assets/step3.png) |

To remove it, open Settings in Ruzzhound and click **Uninstall Ruzzhound**.

## Build it yourself

See [docs/BUILDING.md](docs/BUILDING.md). How it works inside: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## License

The code is under the [MIT License](LICENSE). The lists come from IPdeny, DB-IP, v2fly and public reports, and have their own terms: see [NOTICES.md](NOTICES.md). Powered by IPDENY.COM IP database. [IP Geolocation by DB-IP](https://db-ip.com).
