// Puts a label in front of every link to a listed site, also in what a chat or a search page adds later. Reads only the
// addresses of links. The one exception is the editor of Wikipedia, see checkEditor.
(() => {
  if (globalThis.ruzzhoundLabels) return;
  // Opened from the window on a page where Ruzzhound does not work by itself: one look for each click, and no more.
  const isOnce = globalThis.ruzzhoundOnce === true;
  const { Sites, isList } = globalThis.Ruzzhound, ui = globalThis.ruzzhoundUI;
  const PAUSE = 100;  // milliseconds between two looks at a page that keeps changing
  let sites = null, timer = 0, lastLook = -PAUSE, told = "", lastCount = 0;
  const fresh = new Set();  // parts of the page that are new
  let known = new WeakMap();  // link: { href, found, label, times }
  const labels = new Map();  // label: link
  const twins = new Set();  // links without a label, because one beside them goes to the same page and has it

  /** Also a picture that comes from the style sheet, or an empty link with a name that lies over a card. */
  const isPicture = (anchor) => !!anchor.querySelector("img, picture, svg, video, canvas") || !!(anchor.ariaLabel || anchor.title)
    || [anchor, ...anchor.querySelectorAll("*")].some((part) => getComputedStyle(part).backgroundImage !== "none");

  function place(anchor) {
    const before = known.get(anchor);
    // The page drew the link again and our label went with it. Not for ever, or the two would fight.
    if (before?.href === anchor.href && (!before.found || before.label?.isConnected || !before.label || before.times > 20)) return before;
    if (before?.label) drop(before.label);
    twins.delete(anchor);
    const found = sites.findAnchor(anchor);
    const entry = { href: anchor.href, found, label: null, times: (before?.times ?? 0) + 1 };
    known.set(anchor, entry);
    // Never inside a text that somebody writes: the label would become part of it. A picture has no place for it.
    if (!found || anchor.isContentEditable) return entry;
    const hasText = anchor.textContent.trim() !== "";
    if (!hasText && !isPicture(anchor)) {
      known.delete(anchor);  // The text may still come.
      return entry;
    }
    // Search results link the same page several times.
    const box = anchor.closest("li, tr, p, article, dd") ?? anchor.parentElement?.parentElement;
    const isTwice = box && [...box.querySelectorAll("a[href]")].some((other) => other !== anchor && known.get(other)?.label?.isConnected
      && known.get(other).found.url === found.url);
    if (isTwice) {
      twins.add(anchor);
      return entry;
    }
    entry.label = ui.label(found);
    labels.set(entry.label, anchor);
    ui.mark(anchor, entry.label);
    // Chats show sources as small buttons with a fixed size. There and at a picture the label goes in front, in a line of text inside the link.
    const style = getComputedStyle(anchor);
    if (!hasText || style.overflowX !== "visible" || /inline-|flex|grid/.test(style.display)) anchor.before(entry.label); else anchor.prepend(entry.label);
    return entry;
  }

  /** Takes a label away. A link beside it that did without may need one now. */
  function drop(label) {
    const anchor = labels.get(label);
    if (!anchor) return;  // gone already
    label.remove();
    ui.unmark(anchor);
    labels.delete(label);
    for (const twin of twins) {
      known.delete(twin);
      fresh.add(twin);
    }
    twins.clear();
  }

  /** A label can stay behind when the page takes the link away, or its address. And the page can take only the label away. */
  function tidy() {
    for (const [label, anchor] of labels) {
      const isLink = anchor.isConnected && anchor.hasAttribute("href");
      if (isLink && label.isConnected) continue;
      drop(label);
      if (isLink) fresh.add(anchor); else known.delete(anchor);
    }
  }

  /** Each listed page once, by address. */
  const marked = () => new Map([...labels.values()].map((anchor) => known.get(anchor).found).map((found) => [found.url, found]));

  function look() {
    timer = 0;
    lastLook = performance.now();
    if (!sites) return;
    tidy();
    // Twice, because a label that goes can bring a twin back.
    for (let round = 0; round < 2 && fresh.size; round++) {
      const parts = [...fresh];
      fresh.clear();
      for (const part of parts) {
        if (!part.isConnected) continue;
        if (part.matches("a[href]")) place(part);
        for (const anchor of part.querySelectorAll("a[href]")) place(anchor);
      }
    }
    const count = labels.size ? marked().size : 0;
    if (count !== lastCount) {
      lastCount = count;
      // Fails after an update of the extension, until the page is loaded again.
      try { chrome.runtime.sendMessage({ type: "labels", count }).catch(() => {}); } catch { /* the same */ }
    }
    if (isWikipedia) checkEditor();
  }
  const isWikipedia = /(^|\.)wikipedia\.org$/.test(location.hostname);

  function lookAtAll() {
    fresh.add(document.documentElement);
    clearTimeout(timer);
    look();
  }

  /** Tells somebody who edits an article that its text has a listed source. The text stays in the page. */
  function checkEditor() {
    const editor = document.querySelector(".ve-ce-documentNode, .cm-content, #wpTextbox1");
    if (!editor) return;
    const text = editor.matches(".ve-ce-documentNode")
      ? [...editor.querySelectorAll("a[href]")].map((anchor) => anchor.href).join("\n") : editor.value ?? editor.textContent;
    const found = [...new Map(sites.findInText(text).map((item) => [item.site, item])).values()];
    const names = found.map((item) => item.site).sort().join(", ");
    if (names === told) return;
    told = names;
    if (!found.length) return ui.close();
    ui.show({
      title: found.length === 1 ? "A source to look at" : `${found.length} sources to look at`,
      text: `The text you are editing has ${names}. An article about propaganda can have good reasons for that. You decide.`,
      rows: [...new Map(found.map((item) => [item.proof, item])).values()].slice(0, 3).map(ui.source),
    });
  }

  /** At once after a quiet moment, and then at most ten times a second. */
  const later = () => { timer ||= setTimeout(look, Math.max(0, lastLook + PAUSE - performance.now())); };

  /** Only what is new: a chat that types would otherwise make us read all its links again for each word. */
  function changed(records) {
    for (const { type, target, addedNodes } of records) {
      if (type === "attributes") fresh.add(target);
      for (const node of addedNodes) if (node.nodeType === Node.ELEMENT_NODE && node.className !== "ruzzhound") fresh.add(node);
      // The text of a link can come after the link itself.
      const anchor = addedNodes.length && target.closest?.("a[href]");
      if (anchor) fresh.add(anchor);
    }
    if (fresh.size || labels.size) later();
  }
  if (!isOnce && isWikipedia) document.addEventListener("input", later, { capture: true, passive: true });

  function use(list) {
    if (!isList(list)) return;
    sites = new Sites(list);
    for (const label of [...labels.keys()]) drop(label);
    known = new WeakMap();
    lookAtAll();
  }
  const saved = chrome.storage.local.get("list"), observer = new MutationObserver(changed);
  let isStopped = isOnce;

  /** "Every website" was turned off. Open pages stop too, apart from the few where Ruzzhound always works. */
  function stop() {
    isStopped = true;
    observer.disconnect();
    clearTimeout(timer);
    for (const label of [...labels.keys()]) drop(label);
    fresh.clear();
    ui.close();
    if (lastCount) chrome.runtime.sendMessage({ type: "labels", count: lastCount = 0 }).catch(() => {});
  }

  /**
   * The list loads while the page still arrives. The first look waits for the page's text, not for its pictures, and not
   * long: some pages send their text in pieces.
   */
  async function start() {
    const readable = document.readyState === "loading" && new Promise((done) => {
      document.addEventListener("DOMContentLoaded", done, { once: true });
      setTimeout(done, 500);
    });
    const { list } = await saved;
    await readable;
    if (isStopped) return;
    observer.observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ["href"] });
    // The window may have looked already, while the page was still coming in.
    if (sites) lookAtAll(); else use(list);
  }
  if (!isOnce) start();
  chrome.storage.onChanged.addListener((changes, area) => {
    if (isStopped || area !== "local") return;
    if (changes.everywhere?.newValue === false && !globalThis.ruzzhoundHere) stop(); else if (changes.list) use(changes.list.newValue);
  });

  /** For the window of the extension. */
  async function summary() {
    if (!sites) use((await saved).list);
    lookAtAll();
    const found = marked(), networks = {};
    for (const { name, code } of found.values()) (networks[name] ??= { name, code, count: 0 }).count++;
    return { marked: found.size, networks: Object.values(networks).sort((a, b) => b.count - a.count) };
  }

  /** Brings the next label of a network into view. */
  let turn = 0;
  function go(name) {
    const places = [...labels].filter(([label, anchor]) => label.isConnected && known.get(anchor)?.found?.name === name).map(([label]) => label)
      .sort((a, b) => (a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1));
    const place = places[turn++ % places.length];
    if (!place) return;
    ui.breathe(place);
    place.scrollIntoView({ block: "center", behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
  }
  globalThis.ruzzhoundLabels = { summary, go };
})();
