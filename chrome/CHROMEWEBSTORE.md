# Chrome Web Store: Ruzzhound

Last updated: 2026-12-18. Everything the developer dashboard asks for, ready to copy. Status: version 1.0.0 is public in the store since 2026-12-18 (submitted for review on 2026-12-17). A new version does not publish itself after approval. Item ID: `bjggecedohlbinmpcakgfkicadkcplng`.

Store page: https://chromewebstore.google.com/detail/ruzzhound-spot-russian-pr/bjggecedohlbinmpcakgfkicadkcplng

The website and the README show Google's "Available in the Chrome Web Store" badge (`site/assets/chrome-web-store.png`, from https://developer.chrome.com/docs/webstore/branding). Google's rules for it: only its size may change, it always opens our page in the store, and it is not the main thing on a page. On the website its corners are rounded with CSS, on Lesly's ask of 2026-12-18; the file itself is unchanged. If Google objects, take `border-radius` off `.store img` in `site/assets/style.css`.

The "Add to Chrome" buttons on the home page show Google's Chrome logo (`site/assets/chrome-logo.svg`, the file from google.com/chrome, unchanged), on Lesly's ask of 2026-12-18. Google offers its badge for this, not the logo by itself. If Google objects, put a neutral icon back. Take it off if the extension ever leaves the store.

Change this file whenever the manifest, the look or the privacy text changes. `scripts/pack-extension.sh` makes the upload and leaves this file out.

## Store listing

**Name** (from the manifest)

Ruzzhound: spot Russian propaganda links

**Summary** (from the manifest, 127 of 132 characters)

Labels links to documented Russian propaganda sites, with the proof. Checks if a page really comes from the newspaper it names.

**Description**

```
Ruzzhound puts a red label on links to documented Russian propaganda sites, so you see it before you click.

Hundreds of sites look like normal news, but republish Kremlin content or copy real newspapers. They end up in articles, search results and AI answers. Ruzzhound shows you which links lead there, and who says so.

WHAT IT DOES
• Labels links while you read. Point at a label to see who named the site, with a link to the report.
• Turns its icon red when a page links to a listed site.
• Checks any page with one click, and takes you to each listed link.
• Tells you when a page calls itself a well-known newspaper but has another address.
• Warns you before a listed site opens, if you turn that on. You can still open it.

WHERE IT WORKS
From the start: Wikipedia, the big search engines, and the AI chats Claude, Copilot and You.com. On any other page, click the dog. To let it work on every website, turn that on in its window. Chrome asks you first.

WHO DECIDES WHAT IS ON THE LIST
Not us. A site gets on the list when a government, the European Union or a known research team named it in public. Every entry shows its source. The list is checked again every week, because a web address can get a new owner.

WHAT IT DOES NOT DO
It does not judge if a story is true. A page without a label is not proven to be fine: new sites appear all the time.

PRIVACY
No account, no ads, no tracking. Ruzzhound reads links in your browser and does not send them anywhere. Once a day it downloads the newest list. Two buttons open another website, and only when you click them: "Find this story" starts a web search with the headline, and "This is wrong" opens a form with the name of the site.

Ruzzhound is free and open source.

Found a mistake, or a site that is missing? Tell us: https://github.com/lesly/ruzzhound/issues
```

**Category**: News & Weather

**Language**: English

## Pictures

In `design/chrome-store/`. The extension in them is real. The pages and the newspaper are made up.

| Picture | Size | File |
|---|---|---|
| Store icon | 128 x 128 | in the upload, `icons/128.png` |
| Screenshot 1 | 1280 x 800 | `screenshot-1-links.png` |
| Screenshot 2 | 1280 x 800 | `screenshot-2-window.png` |
| Screenshot 3 | 1280 x 800 | `screenshot-3-warning.png` |
| Screenshot 4 | 1280 x 800 | `screenshot-4-newspaper.png` |
| Small promo tile | 440 x 280 | `promo-small.png` |
| Marquee promo tile | 1400 x 560 | `promo-large.png` |

## Privacy tab

**Single purpose**

Shows the user which links and pages belong to documented Russian propaganda sites or imitate a newspaper, and where that information comes from.

**Why each permission is needed**

| Permission | Reason |
|---|---|
| activeTab | When the user clicks the toolbar icon, the extension looks at the page in that tab once: it labels links to listed sites and compares the newspaper the page names with its address. Without the click it has no access to that page. |
| alarms | Downloads the newest list of propaganda sites once a day. Sites are added and removed, and an outdated list could label a site that has a new owner. |
| declarativeNetRequestWithHostAccess | Shows a warning page before a listed site opens. Only after the user turned on "Every website" and gave Chrome's permission. The only rules are: send the listed addresses to our warning page, and let one through in the tab where the user chose "Open it anyway". |
| scripting | Puts the labels on the page after a click on the toolbar icon, and on all pages after the user turned on "Every website". All scripts are part of the package. |
| storage | Keeps the list, the names and addresses of well-known newspapers, and whether "Every website" is on. Nothing about the user or the pages they visit is stored. |
| Host permissions | The extension works by itself on Wikipedia, some search engines and AI chats, because links to these sites are often cited there without a warning. It reads the addresses of the links, to label those on the list, and in Wikipedia's editor the text, to tell the editor about a listed source. Access to all websites is optional, off at first, and asked for only when the user turns on "Every website". It is needed to label links and warn on any page, because such links can be anywhere. |

**Remote code** (the dashboard did not ask this on 2026-12-17): No, I am not using remote code. The daily download is a list of names (JSON), never code.

**Data usage**

Google asks to disclose data that is only handled in the browser too.

| Type | Tick | Why |
|---|---|---|
| Website content | Yes | Reads the addresses of links, a page's title and the name it gives itself, in the browser. Not stored. The headline or the name of a site leaves the browser only in the address of a page that the user opens with "Find this story" or "This is wrong". |
| Web history | No | No list of visited pages is made or kept. |
| Everything else | No | Not read. |

All three statements are true and can be ticked: data is not sold or passed on outside the approved use cases, not used for anything but the single purpose, and not used for credit decisions.

**Privacy policy**: https://ruzzhound.com/privacy.html

## Distribution

Free, public, all regions. No payments inside.

**Official URL**: ruzzhound.com

**Homepage**: https://ruzzhound.com/propaganda.html

**Support**: https://github.com/lesly/ruzzhound/issues

Set in the account, for all extensions of the publisher: publisher name, contact email, trader or not.

## Notes for the review team

```
How to test:
1. Open https://fr.wikipedia.org/wiki/Torjok and scroll to the references. Links to tver-news.net and iz.ru have a red label. Point at one to see the source.
2. Open any other website and click the toolbar icon. The window says what it found on that page.
3. Turn on "Every website" in that window and accept Chrome's question. Then open https://rt.com: a warning page comes first, with "Go back" and "Open it anyway".
No account is needed.
```

## Versions

| Version | Date | Changes | Status |
|---|---|---|---|
| 1.0.0 | 2026-12-17 | First version | In review |
