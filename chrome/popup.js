// Opening this window lets Ruzzhound look at the page in front, once. It labels the links there and says who published it.
const { Sites, judge } = globalThis.Ruzzhound;
const EVERYWHERE = { origins: ["https://*/*", "http://*/*"] };
const find = (selector) => document.querySelector(selector);

function card(title, text, { quiet, kind = "", links = [] } = {}) {
  const section = find("#page"), [main, small] = section.querySelectorAll("p"), row = section.querySelector(".row");
  section.className = `card ${kind}`;
  section.querySelector("h2").textContent = title;
  main.textContent = text;
  small.textContent = quiet ?? "";
  small.hidden = !quiet;
  row.replaceChildren(...links.map(([name, href], index) =>
    Object.assign(document.createElement("a"), { textContent: name, href, target: "_blank", rel: "noreferrer noopener", className: index ? "" : "button" })));
  row.hidden = !links.length;
}

const day = (date) => date.toLocaleDateString("en-GB", { day: "numeric", month: "long", year: "numeric" });

async function look(sites, publishers) {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  let page, summary;
  try {
    const where = { tabId: tab.id };
    await chrome.scripting.executeScript({ target: where, files: ["core.js", "ui.js", "labels.js"] });
    [{ result: page }] = await chrome.scripting.executeScript({ target: where, func: () => globalThis.Ruzzhound.readPage(document) });
    [{ result: summary }] = await chrome.scripting.executeScript({ target: where, func: () => globalThis.ruzzhoundLabels.summary() });
  } catch {
    return card("Not on this page", "Chrome does not let extensions look at this page. Open a website and try again.");
  }

  find("#links").hidden = false;
  find("#links p").textContent = summary.marked ? "Links on this page to listed sites" : "No link on this page goes to a listed site.";
  find("#links b").textContent = summary.marked;
  find("#links b").className = summary.marked ? "some" : "";

  const listed = sites.find(page.host);
  if (listed) {
    return card(listed.name, listed.about, {
      kind: "bad", quiet: `Source for ${listed.site}: ${listed.by}, ${day(new Date(listed.on))}.`, links: [["See the proof", listed.proof]],
    });
  }
  const result = judge(page, publishers);
  if (result?.kind === "real") {
    return card(`This is ${result.publisher}`, `${page.host} belongs to ${result.publisher}.`, { kind: "good" });
  }
  if (result) {
    // The headline leaves the Mac only when somebody clicks this.
    const search = `https://duckduckgo.com/?q=${encodeURIComponent(`site:${result.site} ${page.headline}`)}`;
    const links = [[`Open ${result.site}`, `https://${result.site}/`], ["Look for this story there", search]];
    return result.kind === "other"
      ? card(`Is this really ${result.publisher}?`, `This page calls itself ${result.publisher}, but you are on ${page.host}. ${result.publisher} uses ${result.site}.`, {
        kind: "bad", quiet: "It can be a copy, or a site of theirs that we do not know. The search uses DuckDuckGo.", links,
      })
      : card(`Looks a bit like ${result.publisher}`, `${result.publisher} uses ${result.site}, and you are on ${page.host}. Other sites can have good reasons for a similar name.`, {
        quiet: "The search uses DuckDuckGo.", links,
      });
  }
  card("Nothing known about this page", `${page.host} is not on our list, and the page does not call itself one of the ${publishers.length} newspapers we know.`, {
    quiet: "That does not mean that what it says is true.",
  });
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
  if (!list) return card("Still starting", "Close this window and open it again in a moment.");
  const sites = new Sites(list);
  find("#list").textContent = `${sites.count} sites, checked ${day(new Date(list.updated * 1000))}`;
  await look(sites, publishers);
}
start();
