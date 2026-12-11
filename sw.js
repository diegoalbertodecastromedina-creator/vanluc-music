const VANLUC_APP_URL = "https://diegoalbertodecastromedina-creator.github.io/vanluc-music/";

self.addEventListener("install", (event) => {
  self.skipWaiting();
});

self.addEventListener("activate", (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener("push", (event) => {
  let data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (_) {
    data = { body: event.data ? event.data.text() : "" };
  }

  const caller = String(data.caller_name || "Un contacto");
  const mode = data.mode === "video" ? "videollamada" : "llamada de voz";
  const title = data.title || "VANLUC CONNECT";
  const options = {
    body: data.body || caller + " te está llamando (" + mode + ").",
    icon: "./favicon.png",
    badge: "./favicon.png",
    tag: data.call_id ? "vanluc-call-" + data.call_id : "vanluc-incoming-call",
    renotify: true,
    requireInteraction: true,
    vibrate: [300, 150, 300, 150, 500],
    data: {
      call_id: data.call_id || null,
      conversation_id: data.conversation_id || null,
      mode: data.mode || "audio",
      url: data.url || VANLUC_APP_URL
    }
  };

  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const info = event.notification.data || {};
  const target = new URL(info.url || VANLUC_APP_URL);
  if (info.call_id) target.searchParams.set("incoming_call", info.call_id);
  if (info.conversation_id) target.searchParams.set("conversation_id", info.conversation_id);
  if (info.mode) target.searchParams.set("call_mode", info.mode);

  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of windows) {
      if ("focus" in client) {
        await client.focus();
        client.postMessage({
          type: "VANLUC_INCOMING_CALL",
          call_id: info.call_id,
          conversation_id: info.conversation_id,
          mode: info.mode || "audio"
        });
        return;
      }
    }
    await self.clients.openWindow(target.toString());
  })());
});
