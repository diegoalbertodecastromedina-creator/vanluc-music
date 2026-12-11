self.addEventListener("push", function (event) {
  let payload = {};
  try { payload = event.data ? event.data.json() : {}; }
  catch (error) { payload = { title: "VANLUC", body: event.data ? event.data.text() : "Tienes un mensaje nuevo." }; }

  const title = payload.title || "VANLUC MUSIC";
  const options = {
    body: payload.body || "Tienes un mensaje nuevo.",
    icon: "/vanluc-music/assets/vanluc-mark.svg",
    badge: "/vanluc-music/assets/vanluc-mark.svg",
    tag: payload.tag || "vanluc-chat-message",
    renotify: true,
    data: { url: payload.url || "/vanluc-music/" }
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener("notificationclick", function (event) {
  event.notification.close();
  const target = new URL(event.notification.data && event.notification.data.url || "/vanluc-music/", self.location.origin).href;
  event.waitUntil((async function () {
    const windows = await clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of windows) {
      if (client.url.startsWith(self.location.origin) && "focus" in client) {
        await client.focus();
        if ("navigate" in client && client.url !== target) await client.navigate(target);
        return;
      }
    }
    if (clients.openWindow) await clients.openWindow(target);
  })());
});
