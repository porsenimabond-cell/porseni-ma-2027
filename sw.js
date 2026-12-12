// Service worker PORSENI MA 2027: situs tetap bisa dibuka saat sinyal lemah/putus.
// Halaman diambil dari internet dulu; jika gagal, dipakai salinan terakhir.
// Data Supabase & unggahan Cloudinary TIDAK pernah disimpan di cache.
const CACHE = 'porseni-2027-v1';
const CDN_HOSTS = ['cdn.tailwindcss.com', 'unpkg.com', 'cdn.jsdelivr.net', 'cdn.sheetjs.com', 'fonts.googleapis.com', 'fonts.gstatic.com', 'res.cloudinary.com'];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(['./'])).catch(() => {}));
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);

  // Jangan sentuh API data
  if (url.hostname.endsWith('supabase.co') || url.hostname === 'api.cloudinary.com' || url.hostname === 'api.qrserver.com') return;

  // Halaman situs: network-first, cadangan cache
  if (req.mode === 'navigate' || (url.origin === self.location.origin)) {
    e.respondWith(
      fetch(req).then((res) => {
        if (res && res.ok) {
          const copy = res.clone();
          caches.open(CACHE).then((c) => c.put(req.mode === 'navigate' ? './' : req, copy));
        }
        return res;
      }).catch(() => caches.match(req).then((r) => r || caches.match('./')))
    );
    return;
  }

  // Library CDN & gambar: pakai cache, perbarui di belakang layar
  if (CDN_HOSTS.includes(url.hostname)) {
    e.respondWith(
      caches.open(CACHE).then((c) => c.match(req).then((cached) => {
        const network = fetch(req).then((res) => {
          if (res && (res.ok || res.type === 'opaque')) c.put(req, res.clone());
          return res;
        }).catch(() => cached);
        return cached || network;
      }))
    );
  }
});
