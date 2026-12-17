// Opening this window lets Ruzzhound look at the page in front, once. It labels the links there and says who published it.
const { Sites, judge } = globalThis.Ruzzhound, ui = globalThis.ruzzhoundUI;
const EVERYWHERE = { origins: ["https://*/*", "http://*/*"] };
const find = (selector) => document.querySelector(selector);
const MARKS = { good: "check", clear: "check", warn: "look", bad: "look", none: "pause" };

/** kind: good is green and only for a newspaper at its own address. clear is blue: nothing found is not the same as fine. */
function state(kind, title, detail, actions = []) {
  document.documentElement.dataset.state = kind;
  const body = ui.shield(MARKS[kind], "inherit"), ring = ui.shield(MARKS[kind], "inherit");
  body.setAttribute("class", "body");
  ring.setAttribute("class", "ring");
  ring.lastChild.remove();
  find("#shield").replaceChildren(ring, body);
  find("h1").textContent = title;
  find("#detail").textContent = detail;
  find("#actions").replaceChildren(...actions.map(([name, href]) => ui.link(name, href)));
  find("#actions").hidden = !actions.length;
}

function showSource(found) {
  const row = ui.source(found);
  find("#proof").href = found.proof;
  find("#proof").replaceChildren(...row.childNodes);
  find("#proof").hidden = false;
}

function showNetworks(networks, tab) {
  find("#networks").replaceChildren(...networks.map(({ name, code, count }) => {
    const item = document.createElement("li"), button = ui.element("button", "", { type: "button", title: "Show it on the page" });
    button.append(ui.element("i", code, { className: "pill" }), ui.element("span", name), ui.element("b", String(count)), ui.chevron());
    button.addEventListener("click", () => chrome.scripting.executeScript({
      target: { tabId: tab.id }, func: (name) => globalThis.ruzzhoundLabels.go(name), args: [name],
    }));
    item.append(button);
    return item;
  }));
  find("#networks").hidden = !networks.length;
}

async function look(sites, publishers) {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  let page, summary;
  try {
    const where = { tabId: tab.id };
    await chrome.scripting.executeScript({ target: where, func: () => { globalThis.ruzzhoundOnce ??= !globalThis.ruzzhoundLabels; } });
    await chrome.scripting.executeScript({ target: where, files: ["core.js", "ui.js", "labels.js"] });
    [{ result: page }] = await chrome.scripting.executeScript({ target: where, func: () => globalThis.Ruzzhound.readPage(document) });
    [{ result: summary }] = await chrome.scripting.executeScript({ target: where, func: () => globalThis.ruzzhoundLabels.summary() });
  } catch {
    return state("none", "Not on this page", "Chrome keeps extensions out here. Open a website and try again.");
  }
  showNetworks(summary.networks, tab);

  const listed = sites.find(page.host);
  if (listed) {
    showSource(listed);
    return state("bad", listed.name, listed.about);
  }
  const result = judge(page, publishers);
  if (result && result.kind !== "real") {
    // The headline leaves the computer only when somebody clicks this.
    const search = `https://duckduckgo.com/?q=${encodeURIComponent(`site:${result.site} ${page.headline}`)}`;
    const actions = [[`Open ${result.site}`, `https://${result.site}/`], ["Find this story", search]];
    return result.kind === "other"
      ? state("bad", `Is this really ${result.publisher}?`, `The page says so, but you are on ${page.host}. ${result.publisher} uses ${result.site}. It can be a copy, or a site of theirs that we do not know.`, actions)
      : state("warn", `Looks like ${result.publisher}`, `${result.publisher} uses ${result.site}, and you are on ${page.host}. Others can have a similar name for good reasons.`, actions);
  }
  if (summary.marked) {
    return state("warn", summary.marked === 1 ? "1 link to look at" : `${summary.marked} links to look at`, `${result ? `${page.host} belongs to ${result.publisher}. ` : ""}${summary.marked === 1 ? "It goes" : "They go"} to sites on the list and ${summary.marked === 1 ? "has" : "have"} a label on the page.`);
  }
  if (result) return state("good", `This is ${result.publisher}`, `${page.host} belongs to ${result.publisher}. No link here goes to a listed site.`);
  state("clear", "No listed links here", "That does not mean that what the page says is true.");
}

function age(seconds) {
  const minutes = Math.max(0, Math.round((Date.now() / 1000 - seconds) / 60));
  if (minutes < 60) return `${minutes} min ago`;
  return minutes < 48 * 60 ? `${Math.round(minutes / 60)} hr ago` : `${Math.round(minutes / 1440)} days ago`;
}

async function start() {
  const { list, publishers } = await chrome.storage.local.get(["list", "publishers"]);
  const toggle = find("#everywhere");
  toggle.checked = await chrome.permissions.contains(EVERYWHERE);
  toggle.addEventListener("change", async () => {
    const isOn = toggle.checked;
    try {
      const isDone = await (isOn ? chrome.permissions.request(EVERYWHERE) : chrome.permissions.remove(EVERYWHERE));
      if (isDone) await chrome.runtime.sendMessage({ type: "apply" });
    } catch { /* The switch shows below what Chrome says. */ }
    toggle.checked = await chrome.permissions.contains(EVERYWHERE);
  });
  if (!list) return state("none", "Still starting", "Close this window and open it again in a moment.");
  const sites = new Sites(list);
  find("#count").textContent = sites.count;
  find("#age").textContent = age(list.updated);
  find("#age").title = new Date(list.updated * 1000).toLocaleString("en-GB");
  await look(sites, publishers);
}
start();
