// Smart Split-Cache Service Worker for Cozy Study Homestead
// - ENGINE_CACHE keeps the large Godot runtime (index.wasm ~30.5 MB) across app updates.
// - APP_CACHE updates only index.pck (~2.1 MB) and shell files, applying on the FIRST open!
const WASM_HASH = 'ff9a6dd12862';
const PCK_HASH = 'f1627d600aa6';
const ENGINE_PREFIX = 'cozy-engine-';
const APP_PREFIX = 'cozy-app-';
const LEGACY_PREFIX = 'Cozy Study Homes-sw-cache-';
const ENGINE_CACHE = ENGINE_PREFIX + WASM_HASH;
const APP_CACHE = APP_PREFIX + PCK_HASH;
const OFFLINE_URL = 'index.offline.html';

const SHELL_PRECACHE = [
	'index.html',
	'loading_scene.webp',
	'notification_badge.png',
	'index.icon.png',
	'index.apple-touch-icon.png',
	'index.offline.html',
	'index.manifest.json',
	'qrcode.min.js',
	'jsQR.min.js'
];

const ENGINE_FILES = [
	'index.wasm',
	'index.js',
	'index.audio.worklet.js',
	'index.audio.position.worklet.js'
];

const APP_ASSET_FILES = [
	'loading_scene.webp',
	'notification_badge.png',
	'index.icon.png',
	'index.apple-touch-icon.png',
	'index.offline.html',
	'index.manifest.json',
	'qrcode.min.js',
	'jsQR.min.js'
];

let pckNeedsRefresh = false;

self.addEventListener('install', (event) => {
	event.waitUntil((async () => {
		const cache = await caches.open(APP_CACHE);
		await Promise.allSettled(SHELL_PRECACHE.map((url) => cache.add(url)));
		await self.skipWaiting();
	})());
});

self.addEventListener('activate', (event) => {
	event.waitUntil((async () => {
		const keys = await caches.keys();
		await Promise.all(keys.filter((key) => {
			if (key.startsWith(APP_PREFIX) && key !== APP_CACHE) return true;
			if (key.startsWith(ENGINE_PREFIX) && key !== ENGINE_CACHE) return true;
			if (key.startsWith(LEGACY_PREFIX)) return true;
			return false;
		}).map((key) => caches.delete(key)));
		await self.clients.claim();
	})());
});

function getFileName(urlStr) {
	try {
		const u = new URL(urlStr);
		const parts = u.pathname.split('/');
		return parts[parts.length - 1] || '';
	} catch (_e) {
		return '';
	}
}

async function fetchWithTimeout(request, opts, timeoutMs) {
	const controller = new AbortController();
	const tid = setTimeout(() => controller.abort(), timeoutMs);
	try {
		const reqOpts = Object.assign({}, opts, { signal: controller.signal });
		return await fetch(request, reqOpts);
	} finally {
		clearTimeout(tid);
	}
}

async function networkFirstHtml(event) {
	const cache = await caches.open(APP_CACHE);
	try {
		const res = await fetchWithTimeout(event.request.url, { cache: 'no-store' }, 3000);
		if (res && res.ok) {
			cache.put('index.html', res.clone());
			return res;
		}
	} catch (_e) {}
	const cached = (await cache.match('index.html')) || (await cache.match(event.request));
	if (cached) return cached;
	const offline = await cache.match(OFFLINE_URL);
	return offline || fetch(event.request);
}

async function cacheFirstHtml(event) {
	const cache = await caches.open(APP_CACHE);
	const cached = (await cache.match('index.html')) || (await cache.match(event.request));
	if (cached) return cached;
	return networkFirstHtml(event);
}

async function cacheFirst(cacheName, request) {
	const cache = await caches.open(cacheName);
	const cached = await cache.match(request);
	if (cached) return cached;
	const res = await fetch(request);
	if (res && res.ok) {
		cache.put(request, res.clone());
	}
	return res;
}

async function handlePckFetch(event) {
	const cache = await caches.open(APP_CACHE);
	if (!pckNeedsRefresh) {
		const cached = await cache.match('index.pck');
		if (cached) return cached;
	}
	try {
		const res = await fetch(event.request.url, { cache: 'no-store' });
		if (res && res.ok) {
			pckNeedsRefresh = false;
			cache.put('index.pck', res.clone());
			return res;
		}
	} catch (_e) {
		const fallback = await cache.match('index.pck');
		if (fallback) return fallback;
		throw _e;
	}
	return fetch(event.request);
}

self.addEventListener('fetch', (event) => {
	if (event.request.method !== 'GET') return;
	try {
		if (new URL(event.request.url).origin !== self.location.origin) return;
	} catch (_e) {
		return;
	}
	const isNavigate = event.request.mode === 'navigate';
	const file = getFileName(event.request.url);
	if (file === 'version.json') return;

	if (isNavigate || file === '' || file === 'index.html') {
		const hasBust = event.request.url.includes('?v=') || event.request.url.includes('&v=');
		event.respondWith(hasBust ? networkFirstHtml(event) : cacheFirstHtml(event));
		return;
	}
	if (ENGINE_FILES.includes(file)) {
		event.respondWith(cacheFirst(ENGINE_CACHE, file));
		return;
	}
	if (file === 'index.pck') {
		event.respondWith(handlePckFetch(event));
		return;
	}
	if (APP_ASSET_FILES.includes(file)) {
		event.respondWith(cacheFirst(APP_CACHE, file));
		return;
	}
});

self.addEventListener('message', (event) => {
	const data = event.data;
	if (data && typeof data === 'object' && data.type === 'invalidate-pck') {
		pckNeedsRefresh = true;
		event.waitUntil((async () => {
			const keys = await caches.keys();
			await Promise.all(keys.filter((k) => k.startsWith(APP_PREFIX)).map(async (k) => {
				const c = await caches.open(k);
				await c.delete('index.pck');
			}));
			if (event.ports && event.ports[0]) {
				event.ports[0].postMessage({ ok: true });
			}
		})());
		return;
	}
	if (event.origin && event.origin !== self.origin) {
		return;
	}
	const msg = data || '';
	if (msg === 'claim') {
		self.skipWaiting().then(() => self.clients.claim());
	} else if (msg === 'clear') {
		caches.delete(APP_CACHE);
		caches.delete(ENGINE_CACHE);
	} else if (msg === 'update') {
		self.skipWaiting().then(() => self.clients.claim()).then(() => self.clients.matchAll()).then((all) => all.forEach((c) => c.navigate(c.url)));
	}
});
