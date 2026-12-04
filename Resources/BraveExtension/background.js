// Perch for Brave — service worker. Keeps the newest playing tab as "current" and talks to
// Perch through native messaging (host "local.perch.browser").
const HOST = "local.perch.browser";
let port = null;
let current = null;   // { tab, frame, payload, startedAt }
const latest = new Map();   // tab id -> { frame, payload }

function connect() {
  try {
    port = chrome.runtime.connectNative(HOST);
  } catch (e) { port = null; return; }
  port.onMessage.addListener((cmd) => {
    if (current) chrome.tabs.sendMessage(current.tab, cmd, { frameId: current.frame }).catch(() => {});
  });
  port.onDisconnect.addListener(() => { port = null; setTimeout(connect, 5000); });
  if (current) post(current.payload);
}

function post(payload) {
  if (!port) connect();
  try { port && port.postMessage(payload); } catch (_) { port = null; }
}

chrome.runtime.onMessage.addListener((msg, sender) => {
  if (!msg || msg.type !== "perch-media" || !sender.tab) return;
  const tab = sender.tab.id, frame = sender.frameId, p = msg.payload;
  latest.set(tab, { frame, payload: p });
  const isCurrent = current && current.tab === tab;
  if (p.state === "playing" && (!isCurrent || current.payload.state !== "playing")) {
    current = { tab, frame, payload: p };   // the most recently started tab wins
  } else if (isCurrent) {
    current.payload = p; current.frame = frame;
  } else {
    return;   // another tab's update while it isn't current
  }
  if (p.state === "none") {
    latest.delete(tab);
    // Fall back to another tab that is still playing, if any.
    const other = [...latest.entries()].find(([, v]) => v.payload.state === "playing");
    current = other ? { tab: other[0], frame: other[1].frame, payload: other[1].payload } : null;
    post(current ? { ...current.payload, tab: current.tab } : { state: "none" });
    return;
  }
  post({ ...p, tab });
});

chrome.tabs.onRemoved.addListener((tab) => {
  latest.delete(tab);
  if (current && current.tab === tab) { current = null; post({ state: "none" }); }
});

connect();
