// node --test chrome/tests/*.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import "../core.js";

const { Sites, isList, target, judge } = globalThis.Ruzzhound;
const read = (file) => JSON.parse(readFileSync(new URL(`../lists/${file}`, import.meta.url)));
const list = read("propaganda.json"), publishers = read("publishers.json");
const sites = new Sites(list);
const site = (href) => sites.findLink(href)?.site;

test("finds listed sites and the names under them", () => {
  assert.equal(site("https://france.news-pravda.com/world/2026/1.html"), "news-pravda.com");
  assert.equal(site("http://RT.com./news"), "rt.com");
  assert.equal(sites.find("news-pravda.com").name, "Pravda network");
});

test("never touches sites with a similar name", () => {
  for (const href of [
    "https://www.pravda.com.ua/eng/news/", "https://pravda.sk/", "https://mynews-pravda.com/", "https://news-pravda.com.example.org/",
    "https://start.com/", "https://art.com/", "https://www.unian.ua/", "mailto:a@rt.com", "javascript:void 0", "#rt.com", "/rt.com",
  ]) assert.equal(sites.findLink(href, "https://example.org/"), null, href);
});

test("sees through search engines, networks and archives", () => {
  const page = "https://news-pravda.com/a?b=1", code = encodeURIComponent(page);
  for (const href of [
    `https://www.google.com/url?sa=t&url=${code}`, `https://duckduckgo.com/l/?uddg=${code}`, `https://l.facebook.com/l.php?u=${code}&h=x`,
    `https://www.youtube.com/redirect?q=${code}`, `https://www.bing.com/ck/a?!&p=1&u=a1${Buffer.from(page).toString("base64url")}&ntb=1`,
    `https://web.archive.org/web/20250101000000/${page}`, `https://web.archive.org/web/2025id_/${page}`, "https://archive.ph/2025/news-pravda.com/a",
  ]) assert.equal(site(href), "news-pravda.com", href);
  assert.equal(target("https://www.google.com/search?q=rt.com").hostname, "www.google.com");
  assert.equal(site("https://example.org/?u=https://rt.com"), undefined);
});

test("finds addresses in a text with their line", () => {
  const found = sites.findInText('one\n<a href="https://francais.news-pravda.com/x/1.html">a</a>\n\n[b](http://rt.com/) me@rt.com pravda.com.ua part.com');
  assert.deepEqual(found.map((item) => [item.line, item.address]), [[2, "francais.news-pravda.com/x/1.html"], [4, "rt.com/"]]);
  const hidden = "https://www.google.com/url?q=https%3A%2F%2Fwww.rt.com%2Fnews https://web.archive.org/web/2025/http://rt.com/a https:\\/\\/rt.com\\/b";
  assert.deepEqual(sites.findInText(hidden).map((item) => item.address), ["www.rt.com%2Fnews", "rt.com/a", "rt.com"]);
  const addresses = (text) => sites.findInText(text).map((item) => item.address);
  assert.deepEqual(addresses('<a href="https://rt.com/story">rt.com</a>, <a href="https://rt.com/b">https://rt.com/b</a> <a href="//rt.com/c">c</a>'), ["rt.com/story", "rt.com/b", "rt.com/c"]);
  assert.deepEqual(addresses('<a href="https://rt.com/a"><span>https://rt.com/a</span></a> <a class="x" href="https://example.org/">https://rt.com/a</a> <a href="https://rt.com/p"><img src="https://rt.com/i.jpg"></a>'), ["rt.com/a", "rt.com/p"]);
  assert.deepEqual(addresses("&lt;a href=&quot;https://rt.com/e&quot;&gt;https://rt.com/e&lt;/a&gt; [https://rt.com/m](https://rt.com/m) <abbr>https://rt.com/z</abbr>"), ["rt.com/e", "rt.com/m", "rt.com/z"]);
  assert.deepEqual(addresses("https://www.google.com/search?q=rt.com and rt.com is banned"), []);
  assert.deepEqual(addresses("news-pravda.com\n  rt.com/a  \r\nexample.org"), ["news-pravda.com", "rt.com/a"]);
  assert.equal(sites.findInText("x".repeat(200_000) + ".").length, 0);
  assert.equal(sites.findInText(("a.b.example.com/rt-x " + "\n").repeat(20_000)).length, 0);
});

test("refuses broken lists", () => {
  assert.ok(isList(list));
  const [key, group] = Object.entries(list.groups)[0];
  for (const bad of [
    null, {}, [], "x", { ...list, version: 2 }, { ...list, groups: {} }, { ...list, groups: { [key]: { ...group, sites: [] } } },
    { ...list, groups: { [key]: { ...group, sites: ["pravda.com.ua"] } } }, { ...list, groups: { [key]: { ...group, proof: "javascript:1" } } },
    { ...list, groups: { [key]: { ...group, sites: ["com"] } } },
  ]) assert.equal(!!isList(bad), false);
});

// The publisher check
const page = (host, rest = {}) => ({ host, names: [], title: "", headline: "", hosts: {}, ...rest });
const kind = (...args) => { const found = judge(page(...args), publishers); return found && `${found.kind} ${found.publisher}`; };

test("knows the real newspapers", () => {
  assert.equal(kind("www.lemonde.fr", { names: ["Le Monde.fr"] }), "real Le Monde");
  assert.equal(kind("edition.cnn.com"), "real CNN");
  for (const { name, sites: own } of publishers) {
    for (const one of own) {
      assert.equal(kind(one), `real ${name}`);
      assert.equal(sites.find(one), null, `${one} is a real newspaper and on the list`);
    }
  }
});

test("says nothing where several names live", () => {
  assert.equal(kind("www.radiofrance.fr", { names: ["France Inter"] }), null);
  assert.equal(kind("www.radiofrance.fr", { names: ["franceinfo"] }), null);
  assert.equal(kind("www.abc.net.au", { names: ["triple j"] }), null);
  assert.equal(kind("www.abc.net.au", { names: ["ABC News"] }), null);
  assert.equal(kind("www.20min.ch", { names: ["20 Minutes"] }), null);
});

test("notices a copy", () => {
  assert.equal(kind("lemonde.ltd", { names: ["Le Monde.fr"] }), "other Le Monde");
  assert.equal(kind("actu-direct.info", { names: ["Le Monde"] }), "other Le Monde");
  assert.equal(kind("www.spiegel.ltd", { title: "Krieg in der Ukraine - DER SPIEGEL" }), "other Der Spiegel");
  assert.equal(kind("welt.lol", { names: ["WELT"] }), "other Die Welt");
  assert.equal(kind("guardian-news.info", { names: ["The Guardian"], hosts: { "theguardian.com": 80, "guardian-news.info": 4 } }), "other The Guardian");
  // Hides its name, but the menu still leads to the original.
  assert.equal(kind("blog-x.info", { title: "Skandal | BILD.de", hosts: { "bild.de": 60, "sportbild.bild.de": 5, "blog-x.info": 3 } }), "other Bild");
});

test("does not accuse others", () => {
  // Papers that share a name.
  assert.equal(kind("guardian.ng", { names: ["The Guardian"] }), "maybe The Guardian");
  assert.equal(kind("www.elpais.com.uy", { names: ["EL PAÍS"] }), "maybe El País");
  assert.equal(kind("www.timesofmalta.com", { names: ["Times of Malta"] }), null);
  assert.equal(kind("thesun.my", { names: ["The Sun"] }), "maybe The Sun");
  assert.equal(kind("theindependent.sg", { names: ["The Independent"] }), "maybe The Independent");
  // Articles about a newspaper, and places that carry its stories.
  assert.equal(kind("en.wikipedia.org", { title: "Le Monde - Wikipedia", names: ["Wikipedia"] }), null);
  assert.equal(kind("news.yahoo.com", { title: "Story - Yahoo News", names: ["Yahoo News"], hosts: { "reuters.com": 2, "yahoo.com": 90 } }), null);
  assert.equal(kind("archive.ph", { names: ["Le Monde"] }), null);
  assert.equal(kind("www-lemonde-fr.translate.goog", { names: ["Le Monde"] }), null);
  assert.equal(kind("example.org", { title: "Bild" }), null);
});
