// The page in between. Any website can link here, so it only offers to open an address that is really on the list.
const find = (selector) => document.querySelector(selector);

async function start() {
  const { list } = await chrome.storage.local.get("list");
  const url = globalThis.Ruzzhound.target(location.hash.slice(1));
  const found = url && list && new globalThis.Ruzzhound.Sites(list).find(url.hostname);
  if (!found) {
    find("h1").textContent = "Nothing to see here";
    for (const part of [".address", "#by", "#proof", "#open"]) find(part).hidden = true;
    find("#about").textContent = "This address is not on Ruzzhound's list.";
    return;
  }
  find(".address").textContent = url.href;
  find("#about").textContent = `${found.name}. ${found.about}`;
  find("#by").textContent = `Source for ${found.site}: ${found.by}, ${new Date(found.on).toLocaleDateString("en-GB", { day: "numeric", month: "long", year: "numeric" })}.`;
  find("#proof").href = found.proof;
  find("#open").addEventListener("click", async () => {
    await chrome.runtime.sendMessage({ type: "open", site: found.site });
    location.replace(url.href);
  });
}

find("#back").addEventListener("click", () => {
  if (history.length > 1) history.back(); else window.close();
});
start();
