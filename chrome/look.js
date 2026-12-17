// Comes last when the window looks at a page. Chrome hands the value of this file to the window, so one question is enough.
(async () => ({ page: globalThis.Ruzzhound.readPage(document), ...await globalThis.ruzzhoundLabels.summary() }))();
