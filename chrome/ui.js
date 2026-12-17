// The card that Ruzzhound shows inside a page. It sits in a closed shadow tree, so the page cannot style it and its own
// styles never touch the page. Text from the list only ever goes in as text.
(() => {
  if (globalThis.ruzzhoundUI) return;
  const MISTAKE = "https://github.com/lesly/ruzzhound/issues/new?title=";
  const sheet = new CSSStyleSheet();
  sheet.replaceSync(`
    :host { all: initial !important; }
    * { box-sizing: border-box; margin: 0; }
    .label {
      display: inline-flex; align-items: center; gap: 4px; max-width: 100%; margin: 0 6px 0 0; padding: 1px 7px 1px 5px;
      font: 600 12px/18px system-ui, sans-serif; letter-spacing: 0; text-transform: none; white-space: nowrap; color: #9d1a1d; background: #fde3e1;
      border: 1px solid #f0b6b2; border-radius: 6px; cursor: pointer; vertical-align: middle; user-select: none;
    }
    .label:hover { background: #fbd3d0; }
    .label svg { flex: none; width: 12px; height: 12px; fill: currentColor; }
    :focus-visible { outline: 2px solid #1e6af1; outline-offset: 2px; }
    .card {
      position: fixed; z-index: 2147483647; display: grid; gap: 8px; width: min(340px, calc(100vw - 24px)); padding: 16px;
      font: 400 14px/20px system-ui, sans-serif; color: #18181b; background: #fff; border: 1px solid #e4e4e7; border-radius: 14px;
      box-shadow: 0 12px 40px rgb(21 24 34 / 0.24); text-align: left;
    }
    .card strong { padding-right: 28px; font-size: 15px; font-weight: 700; overflow-wrap: anywhere; }
    .card p { overflow-wrap: anywhere; }
    .card .quiet { font-size: 13px; line-height: 18px; color: #535358; }
    .row { display: flex; flex-wrap: wrap; align-items: center; gap: 8px 16px; margin-top: 4px; }
    a { color: #1a5fdb; font-weight: 600; text-underline-offset: 3px; }
    a.main { padding: 8px 14px; color: #fff; background: #18181b; border-radius: 99px; text-decoration: none; }
    a.main:hover { background: #1e6af1; }
    .close { position: absolute; right: 8px; top: 8px; display: grid; place-items: center; width: 32px; height: 32px; padding: 0; color: #535358; background: none; border: 0; border-radius: 8px; cursor: pointer; }
    .close:hover { background: #f0f0f2; }
    .close svg { width: 14px; height: 14px; stroke: currentColor; stroke-width: 2; stroke-linecap: round; }
    @media (prefers-color-scheme: dark) {
      .card { color: #ededed; background: #292929; border-color: #414141; }
      .card .quiet, .close { color: #b4b4ba; }
      .close:hover { background: #363636; }
      a { color: #7aabff; }
      a.main { color: #0a0a0a; background: #ededed; }
      a.main:hover { color: #fff; }
    }
    @media print { .label, .card { display: none; } }
  `);

  const SVG = "http://www.w3.org/2000/svg";
  function icon(path, box) {
    const svg = document.createElementNS(SVG, "svg"), line = document.createElementNS(SVG, "path");
    svg.setAttribute("viewBox", box);
    svg.setAttribute("aria-hidden", "true");
    line.setAttribute("d", path);
    svg.append(line);
    return svg;
  }
  const WARNING = ["M8 1.2 15.4 14a.9.9 0 0 1-.8 1.3H1.4A.9.9 0 0 1 .6 14zM7.1 5.8l.3 4.4h1.2l.3-4.4zM8 11.2a1 1 0 1 0 0 2 1 1 0 0 0 0-2z", "0 0 16 16"];

  function host(...children) {
    const element = document.createElement("span");
    element.className = "ruzzhound";
    const root = element.attachShadow({ mode: "closed" });
    root.adoptedStyleSheets = [sheet];
    root.append(...children);
    return element;
  }

  function element(tag, text, properties = {}) {
    const made = Object.assign(document.createElement(tag), properties);
    if (text) made.textContent = text;
    return made;
  }

  const day = (text) => new Date(text + "T12:00:00Z").toLocaleDateString("en-GB", { day: "numeric", month: "long", year: "numeric" });
  const link = (text, href, className = "") => element("a", text, { href, target: "_blank", rel: "noreferrer noopener", className });
  const mistake = (about) => link("This is wrong", MISTAKE + encodeURIComponent("Mistake: " + about));

  let open = null;
  function close() {
    open?.element.remove();
    open?.from?.setAttribute("aria-expanded", "false");
    open = null;
  }

  /** Under `from`, or in the corner when there is no label to point to. */
  function show(children, from) {
    close();
    const button = element("button", "", { className: "close", type: "button" });
    button.setAttribute("aria-label", "Close");
    button.append(icon("M2 2 12 12M12 2 2 12", "0 0 14 14"));
    button.addEventListener("click", () => { close(); from?.focus(); });
    const card = element("div", "", { className: "card" });
    card.setAttribute("role", from ? "dialog" : "status");
    card.setAttribute("aria-label", "Ruzzhound");
    card.append(...children, button);
    const shown = host(card);
    document.documentElement.append(shown);
    if (from) {
      const place = from.getBoundingClientRect(), size = card.getBoundingClientRect();
      const below = place.bottom + 8 + size.height < innerHeight;
      card.style.left = Math.max(12, Math.min(place.left, innerWidth - size.width - 12)) + "px";
      card.style.top = Math.max(12, below ? place.bottom + 8 : place.top - size.height - 8) + "px";
      from.setAttribute("aria-expanded", "true");
      button.focus({ preventScroll: true });
    } else {
      card.style.right = card.style.bottom = "16px";
    }
    open = { element: shown, from };
  }
  addEventListener("keydown", (event) => { if (event.key === "Escape") close(); }, true);
  addEventListener("pointerdown", (event) => { if (open?.from && !event.composedPath().includes(open.element)) close(); }, true);
  addEventListener("scroll", () => { if (open?.from) close(); }, { capture: true, passive: true });

  /** What we know about a listed site, with the proof. */
  function explain(found) {
    const row = element("div", "", { className: "row" });
    row.append(link("See the proof", found.proof), mistake(found.site));
    return [
      element("strong", found.name), element("p", found.about),
      element("p", `Source for ${found.site}: ${found.by}, ${day(found.on)}.`, { className: "quiet" }), row,
    ];
  }

  function label(found) {
    const button = element("button", "", { className: "label", type: "button" });
    button.append(icon(...WARNING), found.name);
    button.setAttribute("aria-label", `${found.name}. Why?`);
    button.setAttribute("aria-expanded", "false");
    const made = host(button);
    // The label sits inside a link: a click on it explains, and never opens the link.
    for (const type of ["pointerdown", "mousedown", "mouseup", "pointerup", "click", "auxclick", "keydown"]) {
      button.addEventListener(type, (event) => {
        if (type === "keydown" && event.key !== "Enter" && event.key !== " ") return;
        if (type !== "keydown") event.preventDefault();
        event.stopPropagation();
      });
    }
    button.addEventListener("click", () => (open?.from === button ? close() : show(explain(found), button)));
    return made;
  }

  globalThis.ruzzhoundUI = { label, show, close, explain, element, link, mistake };
})();
