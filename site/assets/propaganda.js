// The link checker. Files and pasted text stay in the browser. Only "Check Wikipedia" asks somebody: Wikipedia itself.
const SHOWN = 300;
const list = fetch("lists/propaganda.json").then((answer) => answer.json());
const sites = list.then((list) => new Ruzzhound.Sites(list));
const many = (count, one, more) => `${count.toLocaleString("en")} ${count === 1 ? one : more}`;

function make(tag, text, properties = {}) {
  return Object.assign(document.createElement(tag), { textContent: text }, properties);
}

/** rows: { title, detail, href } */
function show(box, rows, { found, clean, note, csv }) {
  box.hidden = false;
  box.replaceChildren(make("p", rows.length ? found : clean, { className: rows.length ? "found" : "clean" }));
  if (note) box.append(make("p", note));
  if (!rows.length) return;
  const items = document.createElement("ul");
  for (const row of rows.slice(0, SHOWN)) {
    const item = document.createElement("li");
    item.append(row.href ? make("a", row.title, { href: row.href, target: "_blank", rel: "noreferrer noopener" }) : make("strong", row.title), make("span", row.detail));
    items.append(item);
  }
  box.append(items);
  if (rows.length > SHOWN) box.append(make("p", `These are the first ${SHOWN}. The file has all of them.`));
  const save = make("button", "Save as a table (CSV)", { type: "button" });
  save.addEventListener("click", () => {
    // A cell that starts with = or @ would run as a formula in a spreadsheet.
    const cell = (text) => `"${String(text).replace(/^[=+\-@\t]/, "'$&").replaceAll('"', '""')}"`;
    const url = URL.createObjectURL(new Blob(["\ufeff" + csv.map((line) => line.map(cell).join(",")).join("\r\n")], { type: "text/csv" }));
    make("a", "", { href: url, download: "ruzzhound-links.csv" }).click();
    setTimeout(() => URL.revokeObjectURL(url), 10_000);
  });
  box.append(save);
}

function showProblem(box, text) {
  box.hidden = false;
  box.replaceChildren(make("p", text, { className: "found" }));
}

// Your own website

const checker = document.querySelector("#checker"), checked = checker.querySelector(".results");
let latest = 0;

async function check(texts) {
  const turn = ++latest;
  try {
    const known = await sites, hits = [];
    for (const { name, read } of texts) for (const hit of known.findInText(await read())) hits.push({ ...hit, network: hit.name, name });
    if (turn !== latest) return;
    const places = new Set(hits.map((hit) => hit.site)).size;
    show(checked, hits.map((hit) => ({
      title: hit.address, detail: `${hit.name ? `${hit.name}, line` : "Line"} ${hit.line}. ${hit.network}`,
    })), {
      found: `${many(hits.length, "link", "links")} to ${many(places, "listed site", "listed sites")}`,
      clean: `No links to the ${known.count} listed sites`,
      note: hits.length ? "Look at each one before you change it. If you write about the site itself, add that it is propaganda." : "",
      csv: [["File", "Line", "Address", "Belongs to", "Named by", "Source"], ...hits.map((hit) => [hit.name, hit.line, hit.address, hit.network, hit.by, hit.proof])],
    });
  } catch {
    if (turn === latest) showProblem(checked, "That did not work. Is it a text file? Reload the page and try again.");
  }
}

const useFiles = (files) => { if (files.length) check([...files].map((file) => ({ name: file.name, read: () => file.text() }))); };
const input = checker.querySelector("input"), drop = checker.querySelector(".drop"), paste = checker.querySelector("textarea");
input.addEventListener("change", () => { useFiles(input.files); input.value = ""; });
for (const type of ["dragenter", "dragover", "dragleave", "drop"]) {
  drop.addEventListener(type, (event) => {
    event.preventDefault();
    drop.classList.toggle("over", type === "dragenter" || type === "dragover");
    if (type === "drop") useFiles(event.dataTransfer.files);
  });
}
let wait = 0;
paste.addEventListener("input", () => {
  clearTimeout(wait);
  wait = setTimeout(() => {
    if (paste.value.trim()) return check([{ name: "", read: async () => paste.value }]);
    latest++;
    checked.hidden = true;
  }, 250);
});

// Wikipedia

const wikipedia = document.querySelector("#wikipedia"), articles = wikipedia.querySelector(".results");

async function linksIn(language, site) {
  const found = [];
  let next = {};
  // Wikipedia answers in parts. Ten are more than any of these sites has.
  for (let part = 0; part < 10 && next; part++) {
    const query = new URLSearchParams({
      action: "query", list: "exturlusage", euquery: `*.${site}`, eunamespace: "0", eulimit: "500", format: "json", formatversion: "2", origin: "*", ...next,
    });
    const answer = await fetch(`https://${language}.wikipedia.org/w/api.php?${query}`, { credentials: "omit" });
    if (!answer.ok) throw new Error(answer.status);
    const result = await answer.json();
    if (result.error) throw new Error(result.error.code);
    found.push(...result.query.exturlusage);
    next = result.continue;
  }
  return found;
}

wikipedia.querySelector("form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const button = event.target.querySelector("button"), select = event.target.querySelector("select"), language = select.value;
  button.disabled = true;
  articles.hidden = false;
  try {
    const { groups } = await list;
    // RT and the other banned outlets have thousands of old links. The network is what hides behind other names.
    const wanted = ["pravda", "doppelganger", "meta"].flatMap((key) => (groups[key]?.sites ?? []).map((site) => ({ site, group: groups[key] })))
      .filter(({ site }) => !site.endsWith(".ru"))
      .sort((a, b) => b.site.includes("pravda") - a.site.includes("pravda"));
    const hits = [];
    for (const [index, { site, group }] of wanted.entries()) {
      articles.replaceChildren(make("p", `Asking Wikipedia, site ${index + 1} of ${wanted.length}. ${many(hits.length, "link", "links")} so far.`));
      for (const link of await linksIn(language, site)) hits.push({ ...link, group });
    }
    const page = (title) => `https://${language}.wikipedia.org/wiki/${encodeURIComponent(title.replaceAll(" ", "_"))}`;
    show(articles, hits.map((hit) => ({ title: hit.title, href: page(hit.title), detail: `${hit.url} (${hit.group.name})` })), {
      found: `${many(hits.length, "link", "links")} in ${many(new Set(hits.map((hit) => hit.title)).size, "article", "articles")}`,
      clean: `No article in the ${select.selectedOptions[0].text} Wikipedia links to these sites`,
      csv: [["Article", "Address of the article", "Link", "Belongs to", "Named by", "Source"], ...hits.map((hit) => [hit.title, page(hit.title), hit.url, hit.group.name, hit.group.by, hit.group.proof])],
    });
  } catch {
    showProblem(articles, "Wikipedia did not answer. Wait a minute and try again.");
  }
  button.disabled = false;
});
