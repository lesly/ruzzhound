# Ruzzhound for Chrome

Puts a label in front of links to documented Russian propaganda sites, and tells you when a page calls itself a newspaper but has another address.

[Get it in the Chrome Web Store](https://chromewebstore.google.com/detail/ruzzhound-spot-russian-pr/bjggecedohlbinmpcakgfkicadkcplng). It is free.

## What it does

- **Labels** on Wikipedia, Google, Bing, DuckDuckGo, Claude, Copilot and You.com. Point at a label to see who named the site, with a link to the proof.
- **On any other page**, click the dog. It labels the links there, once, and says who published the page as far as it can tell.
- **Work on every website**, a switch that is off at first. Chrome then asks for your permission. It also shows a page in between before a listed site opens, and speaks up when a page looks like a copy of a newspaper.
- **In the editor of Wikipedia**, it tells you when the text has a listed source. It never changes the text.

The icon turns red when a page links to a listed site. A label glows three times when it comes into view, unless your system asks for less motion.

It does not judge if a story is true. No label does not mean that a site is fine.

## Privacy

Everything happens in your browser. The extension reads the addresses of links, and for the newspaper check the title and the name a page gives itself. It stores and sends none of that. Once a day it downloads the list from ruzzhound.com. "Find this story" opens a search at DuckDuckGo with the headline, and "This is wrong" a form on GitHub with the name of the website, only when you click them.

## Try it from the source

1. Download this repository and open `chrome://extensions` in Chrome.
2. Turn on Developer mode, click Load unpacked and choose this folder.

## Build and test

`node --test chrome/tests/*.mjs` runs the tests. `scripts/pack-extension.sh` makes the file for the Chrome Web Store. There is no build step and no code from others.

The icon is drawn in `design/extension-icon.svg`. 16 and 32 pixels come from `extension-icon-small.svg`, which has fewer details, and from `extension-icon-alert.svg`, the red one for pages with listed links. `rsvg-convert` turns them into pictures.

How a site gets on the list: [docs/PROPAGANDA-LIST.md](../docs/PROPAGANDA-LIST.md).
