// Puts a label in front of every link to a listed site, also in what a chat or a search page adds later. Reads only the
// addresses of links. The one exception is the editor of Wikipedia, see checkEditor.
(() => {
  if (globalThis.ruzzhoundLabels) return;
  // Opened from the window on a page where Ruzzhound does not work by itself: one look for each click, and no more.
  const isOnce = globalThis.ruzzhoundOnce === true;
  const { Sites, isList } = globalThis.Ruzzhound, ui = globalThis.ruzzhoundUI;
  let sites = null, timer = 0, told = "", lastCount = 0, seen = new Map();
  const known = new WeakMap();  // link: { href, found, label, times }
  const labels = new Map();  // label: link

  /** Also a picture that comes from the style sheet, or an empty link with a name that lies over a card. */
  const isPicture = (anchor) => !!anchor.querySelector("img, picture, svg, video, canvas") || !!(anchor.ariaLabel || anchor.title)
    || [anchor, ...anchor.querySelectorAll("*")].some((part) => getComputedStyle(part).backgroundImage !== "none");

  function place(anchor) {
    const before = known.get(anchor);
    // The page drew the link again and our label went with it. Not for ever, or the two would fight.
    if (before?.href === anchor.href && (!before.found || before.label?.isConnected || !before.label || before.times > 20)) return before;
    before?.label?.remove();
    const found = sites.findLink(anchor.href, location.href);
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
    if (isTwice) return entry;
    entry.label = ui.label(found, anchor);
    labels.set(entry.label, anchor);
    // Chats show sources as small buttons with a fixed size. There and at a picture the label goes in front, in a line of text inside the link.
    const style = getComputedStyle(anchor);
    if (!hasText || style.overflowX !== "visible" || /inline-|flex|grid/.test(style.display)) anchor.before(entry.label); else anchor.prepend(entry.label);
    return entry;
  }

  /** A label in front of a link stays behind when the page takes the link away. */
  function tidy() {
    for (const [label, anchor] of labels) {
      if (anchor.isConnected && label.isConnected) continue;
      label.remove();
      labels.delete(label);
    }
  }

  function scan() {
    timer = 0;
    if (!sites) return;
    tidy();
    const pages = new Map();
    for (const anchor of document.querySelectorAll("a[href]")) {
      const { found, label } = place(anchor);
      // Only what has a label, because the window offers to show it.
      if (label?.isConnected) pages.set(found.url, found);
    }
    seen = pages;
    if (pages.size !== lastCount) {
      lastCount = pages.size;
      // Fails after an update of the extension, until the page is loaded again.
      try { chrome.runtime.sendMessage({ type: "labels", count: pages.size }).catch(() => {}); } catch { /* the same */ }
    }
    if (/(^|\.)wikipedia\.org$/.test(location.hostname)) checkEditor();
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

  const later = () => { timer ||= setTimeout(scan, 300); };
  if (!isOnce) new MutationObserver(later).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ["href"] });
  if (!isOnce) document.addEventListener("input", later, { capture: true, passive: true });

  function use(list) {
    if (!isList(list)) return;
    sites = new Sites(list);
    for (const anchor of document.querySelectorAll("a[href]")) {
      known.get(anchor)?.label?.remove();
      known.delete(anchor);
    }
    scan();
  }
  const ready = chrome.storage.local.get("list").then(({ list }) => use(list));
  chrome.storage.onChanged.addListener((changes, area) => { if (!isOnce && area === "local" && changes.list) use(changes.list.newValue); });

  /** For the window of the extension. */
  async function summary() {
    await ready;
    scan();
    const networks = {};
    for (const { name, code } of seen.values()) (networks[name] ??= { name, code, count: 0 }).count++;
    return { marked: seen.size, networks: Object.values(networks).sort((a, b) => b.count - a.count) };
  }

  /** Brings the next label of a network into view. */
  let turn = 0;
  function go(name) {
    const places = [...labels].filter(([label, anchor]) => label.isConnected && known.get(anchor)?.found?.name === name).map(([label]) => label)
      .sort((a, b) => (a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1));
    const place = places[turn++ % places.length];
    place?.scrollIntoView({ block: "center", behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
  }
  globalThis.ruzzhoundLabels = { summary, go };
})();
