// TravelSyncDev service worker v16.05-dev
// Strategy:
// - index.html / navigations: network-first (never stuck on an old version),
//   falling back to cache only when offline.
// - Same-origin static assets + pinned CDN libraries: stale-while-revalidate.
// - Supabase / API requests: never cached (private trip data must stay fresh
//   and must not be stored in the browser cache).
const CACHE_NAME = 'travel-sync-dev-v16.05-sw-v3';
const ASSETS_TO_CACHE = [
  './index.html',
  './manifest.json',
  './Osaka.jpg',
  './icons/icon-192.png',
  './icons/icon-512.png',
  'https://cdn.tailwindcss.com/3.4.1',
  'https://unpkg.com/vue@3.4.21/dist/vue.global.js',
  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.39.7',
  'https://unpkg.com/@phosphor-icons/web@2.0.3',
  'https://cdn.jsdelivr.net/npm/sortablejs@1.15.2/Sortable.min.js'
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME)
      .then((cache) => Promise.all(
        ASSETS_TO_CACHE.map((url) => cache.add(url).catch((err) => console.warn('SW: failed to cache ' + url, err)))
      ))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;

  const url = new URL(req.url);
  // Never cache Supabase data/API or other live APIs.
  if (url.hostname.endsWith('.supabase.co') ||
      url.hostname === 'open.er-api.com' ||
      url.hostname.endsWith('.open-meteo.com')) {
    return;
  }

  const isNavigation = req.mode === 'navigate' ||
    url.pathname.endsWith('/') || url.pathname.endsWith('/index.html');

  if (isNavigation) {
    // Network-first so a new deploy is picked up immediately.
    event.respondWith(
      fetch(req)
        .then((res) => {
          const copy = res.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put('./index.html', copy));
          return res;
        })
        .catch(() => caches.match('./index.html'))
    );
    return;
  }

  // Static assets / pinned CDN: stale-while-revalidate.
  event.respondWith(
    caches.open(CACHE_NAME).then(async (cache) => {
      const cached = await cache.match(req);
      const network = fetch(req)
        .then((res) => {
          if (res && res.status === 200) cache.put(req, res.clone());
          return res;
        })
        .catch(() => cached);
      return cached || network;
    })
  );
});
