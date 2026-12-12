self.addEventListener("install", function (event) {
  event.waitUntil(self.skipWaiting());
});

self.addEventListener("activate", function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener("push", function (event) {
  let payload = {};
  try {
    payload = event.data ? event.data.json() : {};
  } catch (error) {
    payload = { title: "VANLUC", body: event.data ? event.data.text() : "Tienes una notificación nueva." };
  }

  const isCall = Boolean(payload.call_id || payload.caller_name || payload.conversation_id || payload.mode === "video" || payload.mode === "audio");
  const title = payload.title || (isCall ? "VANLUC CONNECT" : "VANLUC MUSIC");
  const options = {
    body: payload.body || (isCall
      ? (String(payload.caller_name || "Un contacto") + " te está llamando (" + (payload.mode === "video" ? "videollamada" : "llamada de voz") + ").")
      : "Tienes un mensaje nuevo."),
    icon: "/vanluc-music/assets/vanluc-mark.svg",
    badge: "/vanluc-music/assets/vanluc-mark.svg",
    tag: payload.tag || (payload.call_id ? "vanluc-call-" + payload.call_id : "vanluc-chat-message"),
    renotify: true,
    data: {
      url: payload.url || "/vanluc-music/",
      call_id: payload.call_id || null,
      conversation_id: payload.conversation_id || null,
      mode: payload.mode || null
    }
  };

  if (isCall) {
    options.requireInteraction = true;
    options.vibrate = [300, 150, 300, 150, 500];
  }
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener("notificationclick", function (event) {
  event.notification.close();
  const info = event.notification.data || {};
  const target = new URL(info.url || "/vanluc-music/", self.location.origin);
  if (info.call_id) target.searchParams.set("incoming_call", info.call_id);
  if (info.conversation_id) target.searchParams.set("conversation_id", info.conversation_id);
  if (info.mode) target.searchParams.set("call_mode", info.mode);

  event.waitUntil((async function () {
    const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of windows) {
      if (client.url.startsWith(self.location.origin) && "focus" in client) {
        await client.focus();
        if (info.call_id || info.conversation_id) {
          client.postMessage({
            type: "VANLUC_INCOMING_CALL",
            call_id: info.call_id,
            conversation_id: info.conversation_id,
            mode: info.mode || "audio"
          });
        } else if ("navigate" in client && client.url !== target.href) {
          await client.navigate(target.href);
        }
        return;
      }
    }
    if (self.clients.openWindow) await self.clients.openWindow(target.href);
  })());
});
