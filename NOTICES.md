# Notices

## Code

Ruzzhound uses Apple's system frameworks and [Sparkle](https://sparkle-project.org) 2.10.0 for app updates. Sparkle is under the MIT License, copyright Andy Matuschak and the Sparkle contributors. Its full license, which also lists the code it includes, is in the [Sparkle repository](https://github.com/sparkle-project/Sparkle/blob/2.10.0/LICENSE).

The switch, status mark, number, entrance and button motion in `App/Design.swift` and `App/ShieldEmblem.swift` are SwiftUI ports of free components from [UI Stacks](https://uistacks.dev) (Switch, Status icon, Rolling number, Timeline and Empty state), copyright Meya Lab Studio, under the MIT License. The text of that license is the same as in [LICENSE](LICENSE), with their copyright line. No UI Stacks Pro item is used.

The photo of Lesly Garreau and the icons of OctoCode, Penflow and Thoughtloft in `App/Assets.xcassets` are not under the MIT License. They belong to Lesly Garreau.

## Country lists

The IP lists come from [IPdeny](https://www.ipdeny.com), copyright IPDeny.com project. IPdeny allows redistribution of its zone files when its copyright file stays with them. That file is kept unchanged in `Core/Sources/RuzzhoundCore/Resources/Lists/Copyrights.txt` and ships inside the app. Checked on 2026-12-15.

IPdeny builds its lists from the databases of the regional internet registries (RIPE, ARIN, APNIC, LACNIC, AFRINIC). Their terms are in the same file. The data may not be used for spam or advertising.

The second list, `db-ip.txt`, is made from the free [DB-IP Lite](https://db-ip.com/db/lite.php) country and network databases, under the [Creative Commons Attribution 4.0 License](https://creativecommons.org/licenses/by/4.0/). [IP Geolocation by DB-IP](https://db-ip.com). Ruzzhound changes the data: it keeps four countries and leaves out everything Ukrainian, networks without a known owner, global services and very small blocks. `scripts/make-extra-lists.py` does this every week. The result is under the same license. Checked on 2026-12-15.

## Site names

`sites.txt` is made from [v2fly/domain-list-community](https://github.com/v2fly/domain-list-community), Copyright (c) 2018-2019 V2Ray, under the MIT License. The text of that license is the same as in [LICENSE](LICENSE), with their copyright line. Ruzzhound takes the lists of some companies, leaves names out and adds a few: see `scripts/make-sites.py`. Checked on 2026-12-16.

## Propaganda sites

`data/propaganda.json` and the lists made from it name sites from public reports:

- [VIGINUM](https://github.com/VIGINUM-FR/Rapports-Techniques), part of the SGDSN, an administration of the French Republic. Reports "Portal Kombat" (data of 27 December 2024) and "RRN" (15 September 2025), marked TLP:CLEAR. French law lets anybody reuse public information that an administration has published, if the source and its date are named and the meaning stays the same (Code des relations entre le public et l'administration, book III, title II). Ruzzhound leaves out sites that are gone or have a new owner.
- [Council Regulation (EU) No 833/2014](https://eur-lex.europa.eu/eli/reg/2014/833/2026-11-27/eng), annex XV, as of 27 November 2026. The regulation names the outlets, Ruzzhound adds their addresses.
- [Meta Threat Research](https://github.com/meta/threat-research), Copyright (c) Meta Platforms, Inc. and its affiliates, under the MIT License. The text of that license is the same as in [LICENSE](LICENSE), with their copyright line.
- [v2fly/domain-list-community](https://github.com/v2fly/domain-list-community), see above, for other addresses of RT.

Checked on 2026-12-17. The fonts in `chrome/fonts` have their licenses beside them.
