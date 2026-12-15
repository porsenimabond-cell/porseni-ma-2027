/* Service Worker Portal PORSENI MA Bondowoso 2027
   Tujuan: halaman tetap bisa dibuka saat sinyal lemah.
   Aturan: selalu ambil versi terbaru dari jaringan; cache hanya sebagai cadangan. */

const CACHE_NAME = 'porseni-ma-2027-v1';
const OFFLINE_URL = './index.html';
const PRECACHE = ['./index.html', './manifest.webmanifest'];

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
    // Hanya file milik portal ini. Supabase, font, dan CDN tidak disentuh.
    if (url.origin !== self.location.origin) return;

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

    // Berkas statis lain: pakai cache dulu, perbarui di latar belakang.
    event.respondWith((async () => {
        const cache = await caches.open(CACHE_NAME);
        const cached = await cache.match(request);
        const network = fetch(request).then((response) => {
            if (response && response.ok) cache.put(request, response.clone());
            return response;
        }).catch(() => null);
        if (cached) return cached;
        const fresh = await network;
        return fresh || Response.error();
    })());
});
