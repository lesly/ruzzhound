// On every website, if the user turned that on: says so when a page calls itself a newspaper whose address it does not have.
(() => {
  if (globalThis.ruzzhoundPublisher || window !== top) return;
  globalThis.ruzzhoundPublisher = true;
  const { readPage, judge } = globalThis.Ruzzhound, ui = globalThis.ruzzhoundUI;
  chrome.storage.local.get("publishers").then(({ publishers }) => {
    const result = publishers && judge(readPage(document), publishers);
    if (result?.kind !== "other") return;
    ui.show({
      title: `Is this really ${result.publisher}?`,
      text: [`This page calls itself ${result.publisher}, but you are on ${location.hostname}. ${result.publisher} uses ${result.site}.`, "It can be a copy, or a site of theirs that we do not know."],
      rows: [ui.foot(ui.link(`Open ${result.site}`, `https://${result.site}/`, "main"), ui.mistake(location.hostname))],
    });
  });
})();
