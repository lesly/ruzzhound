# How an app gets on the list

The [app list](https://ruzzhound.com/apps.html) names real apps made by real people, so every entry is checked by a person. Anyone can send a report, also a false one. Reports only tell us where to look.

1. `scripts/reports.sh` prints the totals.
2. Install the app from its maker or the Mac App Store. Check that the identifier and the team match the report.
3. Use it normally for a while, without choosing or typing a site from one of the countries.
4. Look in Ruzzhound's log. It has to show a block for this app that the app started by itself. Write down the version, what it tried to reach, and why that was blocked: the address is registered there, it is used there, or the site name.
5. One block is not enough. There have to be many over several hours, or blocks on two different days. There is one exception: a single block of our own is enough when other people have publicly reported the same problem with the same maker's servers, and the report is still open. The entry then says how rare it was and links to that report. Look the address up in the registry too, so a mistake in an address list does not count.
6. Add it to the top of the list in `site/apps.html` through a pull request: copy an entry and change every line. Search, country buttons and "Show more" work by themselves. Write the country as Russia, Belarus, Iran or North Korea. Say what Ruzzhound saw, for example "blocked an attempt to reach example.ru, which is registered in Russia". Never say that the app sends data to Russia or spies: a blocked attempt does not show that.
7. Give the entry the app's own icon, 96 by 96 pixels without an empty edge, as `site/assets/app-<name>.png`. Link to its Mac App Store page, or to its maker's website if it is not in the store. Open the link first. If the page is gone, say so instead of linking. Never link to another app of the same maker, or to a site in one of the blocked countries.

When a developer asks for a correction, check the app again with its newest version. Remove the entry if the block is gone or was our mistake.
