// What Ruzzhound draws inside a page, with the parts of the Mac app: its shield, its pills and its notification with the
// dog. Everything sits in closed shadow trees, so the page cannot style it and our styles never touch the page. Text from
// the list only ever goes in as text. Colours and sizes: App/Design.swift, App/Banner.swift and App/ShieldEmblem.swift.
(() => {
  if (globalThis.ruzzhoundUI) return;
  const MISTAKE = "https://github.com/lesly/ruzzhound/issues/new?title=";
  const sheet = new CSSStyleSheet();
  sheet.replaceSync(`
    :host { all: initial !important; }
    * { box-sizing: border-box; margin: 0; }
    .light { --surface: #fff; --ink: #18181b; --muted: #535358; --line: #e7e7ea; --edge: #d4d4d8; --fill: #f0f0f2; --hover: #f0f5ff; --link: #1a5fdb; --bad: #e5484d; --wash: #fdf1f1; --on: #fff; }
    .dark { --surface: #292929; --ink: #ededed; --muted: #aaaaaf; --line: #3a3a3a; --edge: #505050; --fill: #363636; --hover: #2c3340; --link: #7aabff; --bad: #f06464; --wash: #3a2a2b; --on: #0a0a0a; }
    .label, .card { font-family: -apple-system, system-ui, "Segoe UI", Roboto, sans-serif; letter-spacing: 0; text-transform: none; color: var(--ink); }
    .label {
      display: inline-flex; align-items: center; gap: 5px; max-width: 100%; height: 22px; margin: 0 6px 0 0; padding: 0 9px 0 5px;
      font-size: 12px; font-weight: 600; line-height: 1; white-space: nowrap; background: var(--surface); border: 1px solid var(--edge); border-radius: 11px;
      box-shadow: 0 1px 2px rgb(0 0 0 / 0.08); cursor: pointer; vertical-align: middle; user-select: none;
      transition: transform 250ms cubic-bezier(0.22, 1, 0.36, 1), background-color 150ms, border-color 150ms;
    }
    .label:hover, .label[aria-expanded="true"] { background: var(--wash); border-color: var(--bad); }
    .label:active { transform: scale(0.97); }
    .label svg { width: 12px; height: 14px; }
    svg { flex: none; overflow: visible; }
    .mark { fill: none; stroke: #fff; stroke-width: 52; stroke-linecap: round; stroke-linejoin: round; }
    :focus-visible { outline: 2px solid #1e6af1; outline-offset: 2px; }

    .card {
      position: fixed; z-index: 2147483647; width: min(344px, calc(100vw - 24px)); font-size: 12px; line-height: 16px; text-align: left;
      background: var(--surface); border: 1px solid var(--line); border-radius: 16px; box-shadow: 0 4px 10px rgb(0 0 0 / 0.14), 0 16px 40px rgb(0 0 0 / 0.18);
      animation: rise 300ms cubic-bezier(0.22, 1, 0.36, 1);
    }
    .card.notice { top: 16px; right: 16px; animation: in 450ms cubic-bezier(0.22, 1, 0.36, 1); }
    @keyframes rise { from { opacity: 0; transform: translateY(6px); } }
    @keyframes in { from { opacity: 0; transform: translateX(60px); } }
    .top { position: relative; min-height: 92px; display: grid; align-content: center; gap: 3px; padding: 14px 16px 12px 104px; overflow: hidden; border-radius: 15px 15px 0 0; }
    .top img { position: absolute; left: -3px; top: 5px; width: 98px; height: 98px; max-width: none; }
    .top strong { font-size: 14px; line-height: 18px; font-weight: 600; overflow-wrap: anywhere; }
    .top p { color: var(--muted); overflow-wrap: anywhere; }
    .row { display: flex; align-items: center; gap: 10px; min-height: 52px; padding: 8px 14px; color: inherit; text-decoration: none; border-top: 1px solid var(--line); transition: background-color 150ms; }
    a.row:hover { background: var(--hover); }
    .row span { flex: 1; min-width: 0; overflow-wrap: anywhere; }
    .row b { display: block; font-weight: 600; }
    .row small { display: block; font-size: 11px; line-height: 15px; color: var(--muted); }
    .pill { display: grid; place-items: center; flex: none; min-width: 30px; height: 20px; padding: 0 7px; font: 600 11px/1 ui-monospace, Menlo, monospace; color: #fff; background: #1e6af1; border-radius: 10px; }
    .chevron { width: 6px; height: 10px; fill: none; stroke: var(--muted); stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
    .foot { display: flex; flex-wrap: wrap; align-items: center; gap: 8px 14px; padding: 10px 14px; border-top: 1px solid var(--line); }
    .foot a { color: var(--link); font-weight: 500; text-decoration: none; }
    .foot a:hover { text-decoration: underline; text-underline-offset: 3px; }
    .foot a.main { display: inline-flex; align-items: center; height: 32px; padding: 0 14px; font-size: 13px; color: var(--on); background: var(--ink); border-radius: 16px; transition: transform 250ms cubic-bezier(0.22, 1, 0.36, 1); }
    .foot a.main:hover { text-decoration: none; transform: scale(1.02); }
    .close { position: absolute; left: 6px; top: 6px; z-index: 1; display: grid; place-items: center; width: 20px; height: 20px; padding: 0; color: var(--muted); background: var(--fill); border: 0; border-radius: 50%; cursor: pointer; }
    .close::after { content: ""; position: absolute; inset: -6px; }
    .card:not(.notice) .close { opacity: 0; transition: opacity 150ms; }
    .card:hover .close, .card .close:focus-visible { opacity: 1 !important; }
    .close:hover { color: var(--ink); }
    .close svg { width: 8px; height: 8px; stroke: currentColor; stroke-width: 2.4; stroke-linecap: round; }
    @media (prefers-reduced-motion: reduce) { * { animation: none !important; transition: none !important; } }
    @media print { .label, .card { display: none; } }
  `);

  const SVG = "http://www.w3.org/2000/svg";
  function draw(box, ...paths) {
    const svg = document.createElementNS(SVG, "svg");
    svg.setAttribute("viewBox", box);
    svg.setAttribute("aria-hidden", "true");
    for (const [d, attributes = {}] of paths) {
      const path = document.createElementNS(SVG, "path");
      path.setAttribute("d", d);
      for (const [name, value] of Object.entries(attributes)) path.setAttribute(name, value);
      svg.append(path);
    }
    return svg;
  }
  // The outline of the app icon and the marks of the shield in the menu.
  const SHIELD = "M228 0C296 52 376 80 456 84V260C456 400 356 504 228 556C100 504 0 400 0 260V84C80 80 160 52 228 0Z";
  const MARKS = { check: "M137 278L201 345L319 200", look: "M228 150V296M228 384V385", pause: "M182 195V339M274 195V339" };
  const shield = (mark, color) => draw("0 0 456 556", [SHIELD, { fill: color }], [MARKS[mark], { class: "mark", pathLength: "1" }]);
  const chevron = () => {
    const svg = draw("0 0 6 10", ["M1 1l4 4-4 4"]);
    svg.setAttribute("class", "chevron");
    return svg;
  };

  function host(child) {
    const element = document.createElement("span");
    element.className = "ruzzhound";
    const root = element.attachShadow({ mode: "closed" });
    root.adoptedStyleSheets = [sheet];
    root.append(child);
    return element;
  }

  function element(tag, text, properties = {}) {
    const made = Object.assign(document.createElement(tag), properties);
    if (text) made.textContent = text;
    return made;
  }

  /** The page decides, not the Mac: a dark label on a white page looks broken. */
  function theme(place) {
    for (let node = place; node instanceof Element; node = node.parentElement) {
      const [r, g, b, a = 1] = (getComputedStyle(node).backgroundColor.match(/[\d.]+/g) ?? []).map(Number);
      if (a > 0.5) return r * 0.299 + g * 0.587 + b * 0.114 < 110 ? "dark" : "light";
    }
    return "light";
  }

  const day = (text) => new Date(text + "T12:00:00Z").toLocaleDateString("en-GB", { day: "numeric", month: "long", year: "numeric" });
  const link = (text, href, className = "") => element("a", text, { href, target: "_blank", rel: "noreferrer noopener", className });
  const mistake = (about) => link("This is wrong", MISTAKE + encodeURIComponent("Mistake: " + about));

  let open = null, opening = 0, closing = 0;
  function close() {
    clearTimeout(opening);
    clearTimeout(closing);
    open?.element.remove();
    open?.from?.setAttribute("aria-expanded", "false");
    open = null;
  }

  /** Like the app's notification: the dog, a title and a text, then rows. Under `from`, or in the corner without it. */
  function show({ title, text, rows = [] }, from, isFocused = false) {
    close();
    const button = element("button", "", { className: "close", type: "button" });
    button.setAttribute("aria-label", "Close");
    button.append(draw("0 0 10 10", ["M1.500 1.500l7 7M8.500 1.500l-7 7"]));
    button.addEventListener("click", () => { close(); from?.focus(); });
    const top = element("div", "", { className: "top" });
    top.append(element("img", "", { src: chrome.runtime.getURL("art/bite.webp"), alt: "" }), element("strong", title), ...[text].flat().map((line) => element("p", line)));
    const card = element("div", "", { className: `card ${from ? "" : "notice"} ${theme(from ? from.getRootNode().host : document.body)}` });
    card.setAttribute("role", from ? "dialog" : "status");
    card.setAttribute("aria-label", "Ruzzhound");
    card.append(button, top, ...rows);
    const shown = host(card);
    document.documentElement.append(shown);
    if (from) {
      const place = from.getBoundingClientRect(), height = card.offsetHeight, width = card.offsetWidth;
      const isBelow = place.bottom + 8 + height < innerHeight || place.top < height + 16;
      card.style.left = Math.max(12, Math.min(place.left, innerWidth - width - 12)) + "px";
      card.style.top = (isBelow ? place.bottom + 8 : place.top - height - 8) + "px";
      from.setAttribute("aria-expanded", "true");
      // The pointer may travel from the label to the card.
      card.addEventListener("pointerenter", () => clearTimeout(closing));
      card.addEventListener("pointerleave", () => { if (!open?.isPinned) closeSoon(); });
      if (isFocused) button.focus({ preventScroll: true });
    }
    open = { element: shown, from, isPinned: isFocused };
  }
  const closeSoon = () => { clearTimeout(closing); closing = setTimeout(close, 250); };
  addEventListener("keydown", (event) => { if (event.key === "Escape") close(); }, true);
  addEventListener("pointerdown", (event) => {
    const path = event.composedPath();
    // A click on the label itself closes the card there.
    if (open?.from && !path.includes(open.element) && !path.includes(open.from.getRootNode().host)) close();
  }, true);
  addEventListener("scroll", () => { if (open?.from) close(); }, { capture: true, passive: true });

  /** Who named it, with the proof one click away. */
  function source(found) {
    const [by, ...more] = found.by.split(/, |\. /), row = link("", found.proof, "row"), words = element("span");
    words.append(element("b", `Source: ${by}`), element("small", [...more, day(found.on)].join(", ")));
    row.append(element("i", found.code, { className: "pill" }), words, chevron());
    return row;
  }
  function foot(...children) {
    const row = element("div", "", { className: "foot" });
    row.append(...children);
    return row;
  }

  function label(found, place) {
    const button = element("button", "", { className: `label ${theme(place)}`, type: "button" });
    button.append(shield("look", "#e5484d"), found.name);
    button.setAttribute("aria-label", `${found.name}. Why?`);
    button.setAttribute("aria-expanded", "false");
    // The label sits inside a link: a click on it explains, and never opens the link.
    for (const type of ["pointerdown", "mousedown", "mouseup", "pointerup", "click", "auxclick", "keydown"]) {
      button.addEventListener(type, (event) => {
        if (type === "keydown" && event.key !== "Enter" && event.key !== " ") return;
        if (type !== "keydown") event.preventDefault();
        event.stopPropagation();
      });
    }
    const explain = (isFocused) => show({ title: found.name, text: [found.site, found.about], rows: [source(found), foot(mistake(found.site))] }, button, isFocused);
    button.addEventListener("click", () => (open?.from === button && open.isPinned ? close() : explain(true)));
    button.addEventListener("pointerenter", (event) => {
      clearTimeout(closing);
      if (event.pointerType === "mouse" && open?.from !== button) opening = setTimeout(explain, 200, false);
    });
    button.addEventListener("pointerleave", () => {
      clearTimeout(opening);
      if (open?.from === button && !open.isPinned) closeSoon();
    });
    return host(button);
  }

  globalThis.ruzzhoundUI = { label, show, close, source, foot, link, mistake, shield, chevron, element };
})();
