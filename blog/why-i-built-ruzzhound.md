---
title: Why I built Ruzzhound, and how the dog works
description: A server in Finland with a route through Moscow made me wonder what my Mac was doing. How that became Ruzzhound, how it checks connections, and what's next.
date: 2026-12-17
scene: night
character: server, detective
---

On 2 December I was working on one of my servers. It runs in Finland, at Hetzner. I ran a simple network check, and it told me that part of the traffic to that server was answered in Moscow.

I'm Lesly, I made Ruzzhound. This is the story of how that one check turned into a free app, how the app works inside, and why it's only the start.

## A server in Finland, a stop in Moscow

The server itself was fine. The problem was in front of it. Like many sites, mine sits behind Cloudflare, a service with data centers all over the world that carries traffic between a server and the internet. Part of my traffic was going through its data center in Moscow.

I wrote to Hetzner the same evening. They worked it out with Cloudflare, and the route moved to Amsterdam that night. The next morning it was back on Moscow. So I wrote a small script that checks the route every 15 minutes and tells me when Moscow shows up again. It took until 12 December to calm down. It came back once more on the 15th, and was gone 15 minutes later.

> I have no proof that anyone read anything. Internet routes go strange places for boring reasons. What bothered me is that it was happening and I didn't know.

## Then I looked at my Mac

My next thought was simple. If a server I watch can do this without telling me, what about all the apps on my Mac that I don't watch at all?

macOS has no switch for "never connect to this country". So I built one. The first version went out on 15 December.

The first surprise came from a currency converter widget. All by itself, it tried to reach an address in Russia about every two minutes, 66 times in under two and a half hours. Maybe it only wanted exchange rates. But without the dog I would never have known. It's now the first entry on the [list of apps that call Russia](../apps.html).

## About the name

Many Ukrainians write ruzzia, with the Z that the Russian army painted on its vehicles when it invaded. Ruzzhound is a hound that sniffs out ruzzia. Everywhere else, the app and this blog say Russia.

## How the dog checks a connection

Ruzzhound has two parts. The app in your menu bar shows what happens and holds your settings. The real work happens in a system extension, a small part that macOS itself runs in the background. It keeps running when the app is closed, and macOS starts it again after a restart.

macOS shows the extension every new connection an app wants to open, before the app can send anything through it. The dog then asks up to three questions, for each country you block. Russia and Belarus are blocked from the start, and you can add Iran and North Korea. Here is how it goes for Russia.

```steps
Where is this address? | Every country has a list of address ranges. Russia has about 8,600 for IPv4 alone, and finding one address takes about 13 steps. Nothing leaves your Mac to answer this.
Who runs this network? | A second list knows Russian companies that run servers in other countries. A server in Germany on a Russian company's network gets blocked too.
Which site is this? | Most apps say the name of the site at the very start of a connection. Ruzzhound reads only that name, checks it against Russian site endings and 559 Russian company sites, then lets go.
```

If one answer points to a country you block, the connection is stopped and you see which app tried. If none does, the connection goes on and nothing is kept about it.

A second filter watches the packets themselves. It only knows addresses, not names. It catches connections to listed addresses that were already open when you turned Ruzzhound on, and things that are not normal connections, like a ping.

### Lists that check themselves

The address lists come from IPdeny and DB-IP, and the site names from public lists that other people already maintain. Ruzzhound downloads fresh lists once a day. A list is refused when it looks wrong: when it's empty, when it suddenly lost half its addresses, or when it contains addresses that must always work, like Apple's. The old list then stays until a good one arrives.

### It only says "Protection active" when it's true

The green shield is not a guess. The app checks that macOS really runs the filter, that the filter answers, that a list is loaded, and that the filter judged a connection in the last 15 minutes. For that last one it opens a test connection to an address that leads nowhere. Another firewall can stop that test before Ruzzhound sees it, so any other connection the filter judged counts too. If one of these checks fails, the shield says so.

### Your log stays with you

Blocked connections go in a log on your Mac for 7 days, and the log never leaves it. There is no account. Once a day Ruzzhound downloads fresh lists and checks for a new version, and those servers see your IP address, like any download. Besides that, the only thing it can send is a report about one app, when you click Report and then Send. You see the full message first.

## What it can't do

It would not have caught my server story. Cloudflare uses the same addresses all over the world, so an address told nothing about Moscow. And the second list leaves big global services like Cloudflare out on purpose, because blocking them would break a lot of normal sites. A Russian site behind Cloudflare can still be stopped by its name, but my server was not a Russian site.

It can't see past a proxy or iCloud Private Relay, because your Mac only talks to the proxy. It blocks connections, not name lookups. And no list knows every Russian service. I wrote all of it down in [what Ruzzhound cannot see](https://github.com/lesly/ruzzhound/blob/main/docs/LIMITATIONS.md), because you should know before you trust it.

The code is [open source](https://github.com/lesly/ruzzhound). You don't have to take my word for any of this.

## This is only the start

Blocking connections is the part I could build first. But the war Russia runs against the rest of us is bigger than network traffic. There are fake news sites built to look like real ones, and networks of sites that publish thousands of articles a day, which researchers say are written less for people than for search engines and AI chatbots.

I want to do more with Ruzzhound, and that side has started. There is a page that [finds links to those sites](../propaganda.html) on your own website or in Wikipedia. Two more pieces are out now: [an extension for Chrome](https://chromewebstore.google.com/detail/ruzzhound-spot-russian-pr/bjggecedohlbinmpcakgfkicadkcplng) that puts a red label on those links while you read, and a switch in the app that blocks the sites themselves. I'll write more about them here.
