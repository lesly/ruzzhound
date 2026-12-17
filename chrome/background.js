// Keeps the list fresh, counts the labels on each page and looks after "every website". It never learns which pages the
// user opens: nothing is stored and nothing is sent. The only request is for the list itself, once a day.
importScripts("core.js");
const { Sites, isList } = globalThis.Ruzzhound;
const LIST = "https://ruzzhound.com/lists/propaganda.json";
const EVERYWHERE = { origins: ["https://*/*", "http://*/*"] };

const read = async (file) => (await fetch(chrome.runtime.getURL(file))).json();
const bundled = () => read("lists/propaganda.json");

async function currentList() {
  const { list } = await chrome.storage.local.get("list");
  return isList(list) ? list : bundled();
}

/** The newer of the saved and the bundled list, for a new install or a new version. Pages read both lists from here. */
async function prepareList() {
  await chrome.storage.local.set({ publishers: await read("lists/publishers.json") });
  const [saved, ours] = [(await chrome.storage.local.get("list")).list, await bundled()];
  if (!isList(saved) || saved.updated < ours.updated) await chrome.storage.local.set({ list: ours });
}

async function updateList() {
  try {
    const answer = await fetch(LIST, { cache: "no-cache", credentials: "omit", redirect: "error", referrerPolicy: "no-referrer" });
    const list = answer.ok ? await answer.json() : null;
    const old = await currentList();
    // A list that lost more than half of its sites is more likely broken than right.
    if (!isList(list) || list.updated < old.updated || new Sites(list).count * 2 < new Sites(old).count) return;
    await chrome.storage.local.set({ list });
    await applyEverywhere();
  } catch { /* Without internet the saved list stays. */ }
}

/** Labels and the publisher check on every page, and a page in between before a listed site opens. */
async function apply() {
  const isOn = await chrome.permissions.contains(EVERYWHERE);
  const registered = (await chrome.scripting.getRegisteredContentScripts({ ids: ["everywhere"] })).length > 0;
  if (isOn && !registered) {
    await chrome.scripting.registerContentScripts([{
      id: "everywhere", matches: EVERYWHERE.origins, js: ["core.js", "ui.js", "labels.js", "publisher.js"], runAt: "document_start",
      persistAcrossSessions: true,
    }]);
  } else if (!isOn && registered) {
    await chrome.scripting.unregisterContentScripts({ ids: ["everywhere"] });
  }
  // Pages that are open see this and stop.
  await chrome.storage.local.set({ everywhere: isOn });
  const sites = [...new Sites(await currentList()).sites.keys()];
  await chrome.declarativeNetRequest.updateDynamicRules({
    removeRuleIds: [1],
    addRules: isOn ? [{
      id: 1, priority: 1,
      action: { type: "redirect", redirect: { regexSubstitution: chrome.runtime.getURL("warning.html") + "#\\0" } },
      condition: { regexFilter: "^https?://.*", requestDomains: sites, resourceTypes: ["main_frame"] },
    }] : [],
  });
}

/** The window and Chrome itself both ask for this after a change. One at a time. */
let applying = Promise.resolve();
const applyEverywhere = () => (applying = applying.then(apply, apply));

/** Only in this tab. Another one gets the page in between again. */
async function openAnyway(site, tabId) {
  const rules = await chrome.declarativeNetRequest.getSessionRules();
  if (rules.some(({ condition }) => condition.requestDomains.includes(site) && condition.tabIds.includes(tabId))) return;
  await chrome.declarativeNetRequest.updateSessionRules({
    addRules: [{
      id: Math.max(0, ...rules.map((rule) => rule.id)) + 1, priority: 2, action: { type: "allow" },
      condition: { requestDomains: [site], tabIds: [tabId], resourceTypes: ["main_frame"] },
    }],
  });
}

async function start() {
  await prepareList();
  await chrome.alarms.create("list", { delayInMinutes: 1, periodInMinutes: 24 * 60 });
  await applyEverywhere();
}

chrome.runtime.onInstalled.addListener(start);
chrome.runtime.onStartup.addListener(start);
chrome.alarms.onAlarm.addListener((alarm) => { if (alarm.name === "list") updateList(); });
chrome.permissions.onAdded.addListener(applyEverywhere);
chrome.permissions.onRemoved.addListener(applyEverywhere);

chrome.runtime.onMessage.addListener((message, sender, answer) => {
  if (sender.id !== chrome.runtime.id) return;
  if (message.type === "labels" && sender.tab && sender.frameId === 0) {
    // The icon turns red. A number on it would cover the face.
    const tabId = sender.tab.id, name = message.count ? "alert" : "icon";
    const links = message.count === 1 ? "1 link" : `${message.count} links`;
    chrome.action.setIcon({ path: { 16: `/icons/${name}-16.png`, 32: `/icons/${name}-32.png` }, tabId }).catch(() => {});
    chrome.action.setTitle({ title: message.count ? `Ruzzhound: ${links} to listed sites on this page` : "Ruzzhound", tabId }).catch(() => {});
  } else if (message.type === "open" && sender.tab && sender.url?.startsWith(chrome.runtime.getURL("warning.html"))) {
    openAnyway(message.site, sender.tab.id).then(() => answer(true), () => answer(false));
    return true;
  } else if (message.type === "apply" && !sender.tab) {
    applyEverywhere().then(() => answer(true), () => answer(false));
    return true;
  }
});
