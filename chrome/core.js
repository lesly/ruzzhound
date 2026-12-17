// Finds propaganda sites in addresses and text, and compares the newspaper a page names with its address. No part of this
// touches the network. The extension, the link checker on the website and the tests all use this file.
(() => {
  // Where links hide the real address: site, path and the part of the query that holds it.
  const REDIRECTS = [
    [/(^|\.)google\.[a-z.]+$/, ["/url", "/imgres"], ["q", "url", "imgrefurl"]],
    [/(^|\.)bing\.com$/, ["/ck/a"], ["u"]],
    [/(^|\.)duckduckgo\.com$/, ["/l/"], ["uddg"]],
    [/(^|\.)facebook\.com$|(^|\.)instagram\.com$/, ["/l.php", "/"], ["u"]],
    [/(^|\.)youtube\.com$/, ["/redirect"], ["q"]],
    [/(^|\.)reddit\.com$/, ["/media", "/"], ["url"]],
    [/(^|\.)linkedin\.com$/, ["/redir/redirect", "/safety/go"], ["url"]],
    [/(^|\.)vk\.com$/, ["/away.php"], ["to"]],
    [/(^|\.)safelinks\.protection\.outlook\.com$/, ["/"], ["url"]],
  ];
  const ARCHIVE = /^\/(?:web\/)?\d{4,14}(?:[a-z]{2}_)?\/(.+)/;

  const ARCHIVES = /(^|\.)archive\.(org|ph|today|is|li|md|vn|fo)$/;
  /** Hosts whose links can lead somewhere else. */
  const CARRIES = new RegExp([ARCHIVES, ...REDIRECTS.map(([site]) => site)].map((site) => site.source).join("|"));

  function parse(text, base) {
    try {
      const url = new URL(text, base);
      return url.protocol === "https:" || url.protocol === "http:" ? url : null;
    } catch { return null; }
  }

  /** The address a link ends at, also behind a search engine's or an archive's own address. */
  function target(href, base) {
    const url = parse(href, base);
    if (!url) return null;
    const host = url.hostname;
    if (ARCHIVES.test(host)) {
      const inner = url.pathname.match(ARCHIVE)?.[1];
      return (inner && parse(/^https?:/.test(inner) ? inner.replace(/^(https?:)\/+/, "$1//") : "http://" + inner)) || url;
    }
    for (const [site, paths, keys] of REDIRECTS) {
      if (!site.test(host) || !paths.includes(url.pathname)) continue;
      for (const key of keys) {
        let value = url.searchParams.get(key);
        if (value?.startsWith("a1") && key === "u") value = decode64(value.slice(2));  // Bing
        const inner = value && parse(value);
        if (inner) return inner;
      }
    }
    return url;
  }

  function decode64(text) {
    try { return atob(text.replace(/-/g, "+").replace(/_/g, "/")); } catch { return ""; }
  }

  /** Each name above and including the host: a.b.c gives a.b.c, then b.c. */
  function* above(host) {
    const parts = host.toLowerCase().replace(/\.$/, "").split(".");
    for (let index = 0; index < parts.length - 1; index++) yield parts.slice(index).join(".");
  }

  /** Refuses a list that is not what the website makes, so a broken download never replaces a good one. */
  function isList(list) {
    const groups = list?.version === 1 && Number.isInteger(list.updated) && list.groups && Object.values(list.groups);
    return !!groups?.length && groups.every((group) =>
      ["name", "code", "about", "by", "on", "proof"].every((field) => typeof group[field] === "string" && group[field].length < 400)
        && group.proof.startsWith("https://") && Array.isArray(group.sites) && group.sites.length
        && group.sites.every((site) => /^[a-z0-9-]+(\.[a-z0-9-]+)+$/.test(site) && !site.endsWith(".ua")));
  }

  /** Inside <a ...>here</a> or [here](...): what a link shows, not where it goes. Also in HTML that is escaped. */
  function isShownText(text, start, end) {
    if (text.startsWith("](", end)) return true;
    const before = text.slice(Math.max(0, start - 3000), start).replace(/&lt;|\\u003c/gi, "<").replace(/&gt;|\\u003e/gi, ">");
    const opened = [...before.matchAll(/<a\s/gi)].at(-1);
    if (!opened) return false;
    const inside = before.slice(opened.index);
    return inside.includes(">") && !/<\\?\/a/i.test(inside);
  }

  class Sites {
    constructor(list) {
      this.updated = list.updated;
      this.sites = new Map();
      this.hosts = new Map();
      for (const { sites, ...group } of Object.values(list.groups)) for (const site of sites) this.sites.set(site, group);
    }

    get count() { return this.sites.size; }

    /** {site, name, about, by, on, proof}, or null. A site includes the names under it. */
    find(host) {
      for (const site of above(host)) if (this.sites.has(site)) return { site, ...this.sites.get(site) };
      return null;
    }

    /** The same for a link in a page. The browser knows its host already, so nearly every link is done without reading its address. */
    findAnchor(anchor) {
      const host = anchor.hostname;
      if (!host || (anchor.protocol !== "https:" && anchor.protocol !== "http:")) return null;
      let kind = this.hosts.get(host);
      if (!kind) {
        kind = CARRIES.test(host) ? "carries" : this.find(host) ? "listed" : "fine";
        this.hosts.set(host, kind);
      }
      return kind === "fine" ? null : this.findLink(anchor.href);
    }

    findLink(href, base) {
      const url = target(href, base);
      const found = url && this.find(url.hostname);
      return found ? { ...found, url: url.href } : null;
    }

    /**
     * Every link to a listed site in a text, with its line. For whole exports, so it reads the text once. A site that is only
     * mentioned is no link: an address counts after "//", or when it stands alone on its line.
     */
    findInText(text) {
      const found = [];
      // The rest of the address is only looked at, because another address can hide in it: google.com/url?q=https%3A%2F%2Frt.com
      const pattern = /(?:(?<![\w@.%-])|(?<=%2F))((?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{1,61})(?![\w-])(?=(?::\d+)?((?:\/|%2F)(?:(?!&(?:quot|lt|gt);)[^\s"'<>\])}|\\])*)?)/gi;
      let line = 1, seen = 0;
      for (const match of text.matchAll(pattern)) {
        const group = this.find(match[1]);
        if (!group) continue;
        const start = match.index, end = start + match[0].length + (match[2]?.length ?? 0);
        if (!/(?:\/\/|\\\/\\\/|%2F%2F)$/i.test(text.slice(Math.max(0, start - 6), start))) {
          const isAlone = /(?:^|\n)[ \t]*$/.test(text.slice(Math.max(0, start - 80), start)) && /^[ \t]*(?:\r?\n|$)/.test(text.slice(end, end + 80));
          if (!isAlone) continue;
        }
        if (isShownText(text, start, end)) continue;
        for (; seen < start; seen++) if (text.charCodeAt(seen) === 10) line++;
        found.push({ ...group, line, address: match[1].toLowerCase() + (match[2] ?? "") });
      }
      return found;
    }
  }

  // The publisher check

  /** Le Monde.fr, LE MONDE and le-monde are the same name. */
  const plain = (text) => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim();
  const within = (host, sites) => [...above(host)].some((site) => sites.includes(site));
  // These show pages of others under their own address, and say so.
  const CARRIERS = /(^|\.)(archive\.(org|ph|today|is|li|md|vn|fo)|translate\.goog|googleusercontent\.com|cdn\.ampproject\.org|web\.app\.link)$/;

  /** What a page says about itself. Runs inside the page. */
  function readPage(document) {
    const content = (...names) => names.map((name) => document.querySelector(`meta[property="${name}"],meta[name="${name}"]`)?.content?.trim())
      .find(Boolean) ?? "";
    const hosts = {};
    for (const link of [...document.querySelectorAll("a[href]")].slice(0, 2000)) {
      const host = link.hostname?.replace(/^www\./, "");
      if (host) hosts[host] = (hosts[host] ?? 0) + 1;
    }
    return {
      host: document.location.hostname, names: [content("og:site_name"), content("application-name")].filter(Boolean),
      title: document.title.slice(0, 300), headline: (content("og:title") || document.querySelector("h1")?.textContent || document.title).trim().slice(0, 200),
      hosts,
    };
  }

  /**
   * Compares the newspaper that a page names with its address.
   * kind "real": the address belongs to the newspaper. "other": the page calls itself that newspaper and something else
   * points to it too, but the address is not one we know. "maybe": only one weak sign. null: no newspaper we know.
   */
  function judge(page, publishers) {
    const host = page.host.toLowerCase().replace(/^www\./, "");
    const real = publishers.find((publisher) => within(host, publisher.sites));
    if (real) return { kind: "real", publisher: real.name, site: real.sites[0] };
    // Home of several names, or of another paper with the same one. Nothing to confirm there, and nothing to accuse.
    if (CARRIERS.test(host) || publishers.some((publisher) => publisher.others && within(host, publisher.others))) return null;
    const names = page.names.map(plain);
    const pieces = page.title.split(/\s+[|\u2013\u2014\u00b7:-]\s+|\s*\|\s*/).map(plain);
    const ends = [pieces[0], pieces.at(-1)];
    const label = host.split(".").slice(0, -1).map((part) => plain(part).replace(/ /g, ""));
    const all = Object.values(page.hosts).reduce((sum, count) => sum + count, 0);
    let best = null;
    for (const publisher of publishers) {
      const known = [publisher.name, ...publisher.also].map(plain);
      const isNamed = names.some((name) => known.includes(name));
      const isInTitle = ends.some((piece) => known.includes(piece));
      const own = publisher.sites.map((site) => site.split(".")[0].replace(/-/g, "")).filter((name) => name.length > 3);
      const isInAddress = label.some((part) => own.includes(part));
      // A copied page keeps the menu of the original.
      const linked = Object.entries(page.hosts).reduce((sum, [name, count]) => sum + (within(name, publisher.sites) ? count : 0), 0);
      const isLinked = linked >= 10 && linked * 2 > all;
      const calls = isNamed || isInTitle;
      // Bild and Welt are ordinary words, so the address has to say it too. Papers around the world share names such as
      // The Sun, in their address as well: there only the copied menu counts.
      const isStrong = (isNamed && !publisher.word && !publisher.shared) || (calls && (isLinked || (isInAddress && !publisher.shared)));
      const signs = isNamed * 2 + isInTitle + isInAddress * 2 + isLinked * 2;
      if (signs && (isStrong || isNamed || isInAddress || isLinked) && signs > (best?.signs ?? 0)) {
        best = { kind: isStrong ? "other" : "maybe", publisher: publisher.name, site: publisher.sites[0], signs, calls };
      }
    }
    return best;
  }

  globalThis.Ruzzhound = { Sites, isList, target, readPage, judge };
})();
