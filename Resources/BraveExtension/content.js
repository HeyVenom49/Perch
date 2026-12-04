// Perch for Brave — content script. Watches <video>/<audio> on the page and reports
// what's playing to the extension's service worker. Runs in every frame.
(() => {
  const site = location.hostname.replace(/^www\./, "");

  // Next/previous controls on sites that have them.
  const controls = {
    "youtube.com": { next: ".ytp-next-button", previous: null },
    "music.youtube.com": { next: "ytmusic-player-bar .next-button", previous: "ytmusic-player-bar .previous-button" },
    "open.spotify.com": { next: "[data-testid=control-button-skip-forward]", previous: "[data-testid=control-button-skip-back]" },
    "soundcloud.com": { next: ".skipControl__next", previous: ".skipControl__previous" },
  };
  const ctl = controls[site] || controls[site.split(".").slice(-2).join(".")] || {};

  let current = null;      // the media element we report
  let lastPositionSent = 0;

  function mediaElements() { return Array.from(document.querySelectorAll("video, audio")); }

  function pick() {
    const all = mediaElements().filter(m => m.currentSrc || m.src);
    // Prefer one that is playing; otherwise keep the last one we reported if it's still here.
    return all.find(m => !m.paused && !m.ended && m.readyState > 2) || (all.includes(current) ? current : null);
  }

  function artwork() {
    const md = navigator.mediaSession && navigator.mediaSession.metadata;
    const list = md && md.artwork ? Array.from(md.artwork) : [];
    if (list.length) return new URL(list[list.length - 1].src, location.href).href;
    const og = document.querySelector('meta[property="og:image"]');
    if (og && og.content) return new URL(og.content, location.href).href;
    const icon = document.querySelector('link[rel~="icon"]');
    return icon ? new URL(icon.href, location.href).href : null;
  }

  function report(force) {
    const m = pick();
    if (!m) {
      if (current) { current = null; send({ state: "none" }); }
      return;
    }
    current = m;
    const md = navigator.mediaSession && navigator.mediaSession.metadata;
    const playing = !m.paused && !m.ended;
    const now = Date.now();
    if (!force && playing && now - lastPositionSent < 5000) return;   // position at most every 5 s
    lastPositionSent = now;
    send({
      state: playing ? "playing" : "paused",
      title: (md && md.title) || document.title || site,
      artist: (md && md.artist) || "",
      site,
      artwork: artwork(),
      duration: isFinite(m.duration) ? m.duration : null,
      position: isFinite(m.currentTime) ? m.currentTime : null,
      canNext: !!(ctl.next && document.querySelector(ctl.next)),
      canPrevious: !!ctl.previous || isFinite(m.duration),
    });
  }

  function send(msg) {
    try { chrome.runtime.sendMessage({ type: "perch-media", payload: msg }); } catch (_) { /* extension reloaded */ }
  }

  // Media events don't bubble; listen in the capture phase on the document.
  for (const ev of ["play", "playing", "pause", "ended", "loadedmetadata", "emptied", "seeked"]) {
    document.addEventListener(ev, () => report(true), true);
  }
  document.addEventListener("timeupdate", () => report(false), true);
  window.addEventListener("pagehide", () => { if (current) send({ state: "none" }); });

  chrome.runtime.onMessage.addListener((cmd) => {
    const m = current || pick();
    if (!m) return;
    switch (cmd.action) {
      case "toggle": m.paused ? m.play() : m.pause(); break;
      case "play": m.play(); break;
      case "pause": m.pause(); break;
      case "seek": if (isFinite(cmd.value)) m.currentTime = cmd.value; break;
      case "next": { const b = ctl.next && document.querySelector(ctl.next); if (b) b.click(); break; }
      case "previous": {
        const b = ctl.previous && document.querySelector(ctl.previous);
        if (b) b.click(); else m.currentTime = 0;   // no previous button: restart
        break;
      }
    }
  });
})();
