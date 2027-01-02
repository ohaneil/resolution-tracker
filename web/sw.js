// Keeps a complete copy of the app on the device so it opens with no connection.
// VERSION is stamped by stamp.mjs from the files' contents. Never edit it by hand.
const VERSION = '55bf3a327a';
const FILES = ['./', 'style.css', 'app.js', 'core.js', 'crest.js', 'art.js', 'manifest.webmanifest', 'icon-180.png', 'icon-192.png', 'icon-512.png'];
const CACHE = `resolve-${VERSION}`;

// All files are fetched together, so an update can never mix old and new ones.
self.addEventListener('install', e => e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES.map(f => new Request(f, { cache: 'reload' }))))));
self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k.startsWith('resolve-') && k !== CACHE) await caches.delete(k);
  await self.clients.claim();
})()));
self.addEventListener('message', e => { if (e.data === 'update') self.skipWaiting(); });
self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin) return;
  e.respondWith((async () => (await (await caches.open(CACHE)).match(e.request.mode === 'navigate' ? './' : e.request, { ignoreSearch: true })) ?? fetch(e.request))());
});
