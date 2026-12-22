/* Service Worker Portal PORSENI MA Bondowoso 2027
   Tujuan: halaman tetap bisa dibuka saat sinyal lemah.
   Aturan: selalu ambil versi terbaru dari jaringan; cache hanya sebagai cadangan.
   PENTING: naikkan CACHE_NAME setiap rilis agar cache lama dibuang. */

const CACHE_NAME = 'porseni-ma-2027-v16';
const OFFLINE_URL = './index.html';
const PRECACHE = [
    './index.html',
    './manifest.webmanifest',
    './favicon.png',
    'https://res.cloudinary.com/b01feygr/image/upload/c_pad,w_192,h_192,b_white/v1796430202/Logo_PORSENI_Bondowoso_2027.png',
    'https://res.cloudinary.com/b01feygr/image/upload/c_pad,w_512,h_512,b_white/v1796430202/Logo_PORSENI_Bondowoso_2027.png'
];

// Host yang tidak boleh di-cache (API dinamis / autentikasi).
const NO_CACHE_HOSTS = ['supabase.co', 'supabase.in'];

function isNoCache(url) {
    return NO_CACHE_HOSTS.some((h) => url.hostname.endsWith(h));
}

self.addEventListener('install', (event) => {
    self.skipWaiting();
    event.waitUntil(
        caches.open(CACHE_NAME)
            .then((cache) => cache.addAll(PRECACHE).catch(() => undefined))
    );
});

self.addEventListener('activate', (event) => {
    event.waitUntil((async () => {
        const keys = await caches.keys();
        await Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k)));
        await self.clients.claim();
    })());
});

self.addEventListener('fetch', (event) => {
    const request = event.request;
    if (request.method !== 'GET') return;

    const url = new URL(request.url);
    if (isNoCache(url)) return;

    // Halaman: coba jaringan dulu, pakai cache bila offline.
    if (request.mode === 'navigate') {
        event.respondWith((async () => {
            try {
                const fresh = await fetch(request);
                const cache = await caches.open(CACHE_NAME);
                cache.put(OFFLINE_URL, fresh.clone());
                return fresh;
            } catch (err) {
                const cache = await caches.open(CACHE_NAME);
                const cached = await cache.match(OFFLINE_URL);
                return cached || Response.error();
            }
        })());
        return;
    }

    // Berkas statis (termasuk CDN): pakai cache dulu, perbarui di latar belakang.
    event.respondWith((async () => {
        const cache = await caches.open(CACHE_NAME);
        const cached = await cache.match(request);
        const network = fetch(request).then((response) => {
            if (response && response.ok) cache.put(request, response.clone());
            return response;
        }).catch(() => null);
        if (cached) {
            network.catch(() => null);
            return cached;
        }
        const fresh = await network;
        return fresh || Response.error();
    })());
});
