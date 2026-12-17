// Puts a label in front of every link to a listed site, also in what a chat or a search page adds later. Reads only the
// addresses of links. The one exception is the editor of Wikipedia, see checkEditor.
(() => {
  if (globalThis.ruzzhoundLabels) return;
  const { Sites, isList } = globalThis.Ruzzhound, ui = globalThis.ruzzhoundUI;
  let sites = null, timer = 0, told = "", lastCount = 0;
  const known = new WeakMap();  // link: { href, found, label, times }
  const labels = new Map();  // label: link

  function place(anchor) {
    const before = known.get(anchor);
    // The page drew the link again and our label went with it. Not for ever, or the two would fight.
    if (before?.href === anchor.href && (!before.found || before.label?.isConnected || !before.label || before.times > 20)) return before;
    before?.label?.remove();
    const found = sites.findLink(anchor.href, location.href);
    const entry = { href: anchor.href, found, label: null, times: (before?.times ?? 0) + 1 };
    known.set(anchor, entry);
    // Never inside a text that somebody writes: the label would become part of it. A picture has no place for it.
    if (!found || anchor.isContentEditable || !anchor.textContent.trim()) return entry;
    // Search results link the same page several times.
    const box = anchor.closest("li, tr, p, article, dd") ?? anchor.parentElement?.parentElement;
    const isTwice = box && [...box.querySelectorAll("a[href]")].some((other) => other !== anchor && known.get(other)?.label?.isConnected
      && known.get(other).found.url === found.url);
    if (isTwice) return entry;
    entry.label = ui.label(found);
    labels.set(entry.label, anchor);
    // Chats show sources as small buttons with a fixed size. There the label goes in front, in a line of text inside the link.
    const style = getComputedStyle(anchor);
    if (style.overflowX !== "visible" || /inline-|flex|grid/.test(style.display)) anchor.before(entry.label); else anchor.prepend(entry.label);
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
    const pages = new Set();
    for (const anchor of document.querySelectorAll("a[href]")) {
      const { found } = place(anchor);
      if (found && !anchor.isContentEditable) pages.add(found.url);
    }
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
    ui.show([
      ui.element("strong", found.length === 1 ? "A source to look at" : `${found.length} sources to look at`),
      ui.element("p", `The text you are editing has ${names}.`),
      ...found.slice(0, 3).map((item) => ui.element("p", `${item.site}: ${item.name}. Source: ${item.by}.`, { className: "quiet" })),
      ui.element("p", "An article about propaganda can have good reasons to mention it. You decide.", { className: "quiet" }),
      ui.link("See the proof", found[0].proof),
    ]);
  }

  const later = () => { timer ||= setTimeout(scan, 300); };
  new MutationObserver(later).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ["href"] });
  document.addEventListener("input", later, { capture: true, passive: true });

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
  chrome.storage.onChanged.addListener((changes, area) => { if (area === "local" && changes.list) use(changes.list.newValue); });

  /** For the window of the extension. */
  async function summary() {
    await ready;
    scan();
    return { marked: lastCount };
  }
  globalThis.ruzzhoundLabels = { summary };
})();
