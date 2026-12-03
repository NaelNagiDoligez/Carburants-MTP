// Service worker : l'interface fonctionne hors ligne, les prix viennent du réseau en priorité.
const CACHE = "plein-sud-v44";
const SHELL = ["./", "index.html", "styles.css", "app.js", "garden.js", "theme.js", "catalog.js", "rank.js", "trip.js", "chart.js", "friends.js", "zone.js", "coulisses.html", "confidentialite.html", "manifest.webmanifest", "icons/icon.svg", "fonts/archivo-wdth.woff2", "fonts/young-serif.woff2"];

self.addEventListener("install", (e) => {
  // cache: "reload" : on ne reprend jamais une copie du cache HTTP du navigateur (GitHub Pages la garde 10 min), sinon la
  // « nouvelle » version installée contiendrait l'ancien code.
  e.waitUntil(
    caches.open(CACHE)
      .then((c) => Promise.all(SHELL.map(async (u) => {
        const res = await fetch(new Request(u, { cache: "reload" }));
        if (!res.ok) throw new Error(`${u} : ${res.status}`);
        await c.put(u, res);
      })))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener("activate", (e) => {
  e.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

// Hors ligne : on renvoie la copie en cache, marquée pour que l'appli ne dise pas « à jour ».
async function markOffline(res) {
  const headers = new Headers(res.headers);
  headers.set("x-plein-sud-offline", "1");
  return new Response(await res.blob(), { status: res.status, statusText: res.statusText, headers });
}

self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== "GET" || url.origin !== location.origin) return;
  // Données, pages, scripts et styles : réseau d'abord (prix frais, et surtout page + styles + scripts toujours de la même
  // version : plus besoin de recharger deux fois), cache en secours hors ligne ou si le réseau tarde (3 s) pour le code.
  // Polices et icônes : cache d'abord.
  // vendor/ (MapLibre, ~1 Mo) ne change qu'avec le numéro de version du cache : cache d'abord, jamais revalidé.
  const isVendor = url.pathname.includes("/vendor/");
  const isCode = !isVendor && (/\.(js|css|html|webmanifest)$/.test(url.pathname) || url.pathname.endsWith("/"));
  const networkFirst = !isVendor && (url.pathname.includes("/data/") || e.request.mode === "navigate" || isCode);
  e.respondWith(
    caches.open(CACHE).then(async (cache) => {
      const cached = await cache.match(e.request);
      // « no-cache » : le navigateur revalide toujours auprès du serveur (réponse 304 légère si rien n'a changé).
      const fromNetwork = fetch(e.request.mode === "navigate" ? e.request.url : e.request, networkFirst ? { cache: "no-cache" } : undefined)
        .then((res) => {
          if (res.ok) cache.put(e.request, res.clone());
          return res;
        })
        .catch(() => (cached ? markOffline(cached) : undefined));
      if (!networkFirst) return cached || fromNetwork;
      if (!isCode || !cached) return fromNetwork.then((r) => r || cached);
      // Code : si le réseau est lent, on sert la copie en cache (mise à jour pour la prochaine fois).
      return Promise.race([fromNetwork.then((r) => r || cached), new Promise((ok) => setTimeout(() => ok(cached), 3000))]);
    }),
  );
});
