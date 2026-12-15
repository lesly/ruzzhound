// Search, country buttons and "Show more" for the app list. Without JavaScript the whole list is simply visible.
const step = 30;
const rows = [...document.querySelectorAll(".apps > li")].map((element) => ({
  element,
  text: element.textContent.toLowerCase(),
  where: element.querySelector(".where").textContent,
}));
const tools = document.querySelector(".tools");
const search = tools.querySelector("input");
const choices = tools.querySelector(".choices");
const count = document.querySelector(".count");
const none = document.querySelector(".none");
const more = document.querySelector(".more");
let country = "";
let limit = step;

function show() {
  const words = search.value.toLowerCase().split(/\s+/).filter(Boolean);
  const found = rows.filter((row) => row.where.includes(country) && words.every((word) => row.text.includes(word)));
  const visible = new Set(found.slice(0, limit));
  for (const row of rows) row.element.hidden = !visible.has(row);
  count.textContent = found.length > 1 ? `${found.length} apps, newest first` : `${found.length} ${found.length ? "app" : "apps"}`;
  none.hidden = found.length > 0;
  document.querySelector(".list").hidden = found.length === 0;
  more.hidden = found.length <= limit;
}

function restart() {
  limit = step;
  show();
}

const countries = ["Russia", "Belarus", "Iran", "North Korea"].filter((name) => rows.some((row) => row.where.includes(name)));
if (countries.length > 1) {
  for (const name of ["", ...countries]) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = name || "All";
    button.setAttribute("aria-pressed", String(name === country));
    button.addEventListener("click", () => {
      country = name;
      for (const other of choices.children) other.setAttribute("aria-pressed", String(other === button));
      restart();
    });
    choices.append(button);
  }
}

search.addEventListener("input", restart);
more.addEventListener("click", () => {
  const next = limit;
  limit += step;
  show();
  // The button moves away or disappears, so the keyboard goes on at the first new app.
  rows.filter((row) => !row.element.hidden)[next]?.element.querySelector("summary").focus({ preventScroll: true });
});

// A short list needs no tools, and a very short one can show everything.
if (rows.length > 8) {
  tools.hidden = false;
  count.hidden = false;
  show();
} else if (rows.length < 4) {
  for (const row of rows) row.element.querySelector("details").open = true;
}
