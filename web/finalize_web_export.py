import hashlib
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs")
WASM_PATH = os.path.join(DOCS, "index.wasm")
PCK_PATH = os.path.join(DOCS, "index.pck")
HTML_PATH = os.path.join(DOCS, "index.html")
SW_PATH = os.path.join(DOCS, "index.service.worker.js")
VERSION_PATH = os.path.join(DOCS, "version.json")


def sha256_short(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()[:12]


def main() -> None:
    if not os.path.exists(WASM_PATH) or not os.path.exists(PCK_PATH):
        raise FileNotFoundError("Missing docs/index.wasm or docs/index.pck — run Godot Web export first.")

    wasm_hash = sha256_short(WASM_PATH)
    pck_hash = sha256_short(PCK_PATH)

    with open(HTML_PATH, "r", encoding="utf-8") as f:
        html = f.read()

    html = html.replace("__COZY_PCK_HASH__", pck_hash).replace("__COZY_WASM_HASH__", wasm_hash)

    if "__COZY_" in html or "$GODOT_" in html:
        raise RuntimeError("Leftover unreplaced placeholder token found in docs/index.html!")

    with open(HTML_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write(html)

    sw_code = f"""// Smart Split-Cache Service Worker for Cozy Study Homestead
// - ENGINE_CACHE keeps the large Godot runtime (index.wasm ~30.5 MB) across app updates.
// - APP_CACHE updates only index.pck (~2.1 MB) and shell files, applying on the FIRST open!
const WASM_HASH = '{wasm_hash}';
const PCK_HASH = '{pck_hash}';
const ENGINE_PREFIX = 'cozy-engine-';
const APP_PREFIX = 'cozy-app-';
const LEGACY_PREFIX = 'Cozy Study Homes-sw-cache-';
const ENGINE_CACHE = ENGINE_PREFIX + WASM_HASH;
const APP_CACHE = APP_PREFIX + PCK_HASH;
const OFFLINE_URL = 'index.offline.html';

const SHELL_PRECACHE = [
\t'index.html',
\t'loading_scene.webp',
\t'notification_badge.png',
\t'index.icon.png',
\t'index.apple-touch-icon.png',
\t'index.offline.html',
\t'index.manifest.json',
\t'qrcode.min.js',
\t'jsQR.min.js'
];

const ENGINE_FILES = [
\t'index.wasm',
\t'index.js',
\t'index.audio.worklet.js',
\t'index.audio.position.worklet.js'
];

const APP_ASSET_FILES = [
\t'loading_scene.webp',
\t'notification_badge.png',
\t'index.icon.png',
\t'index.apple-touch-icon.png',
\t'index.offline.html',
\t'index.manifest.json',
\t'qrcode.min.js',
\t'jsQR.min.js'
];

let pckNeedsRefresh = false;

self.addEventListener('install', (event) => {{
\tevent.waitUntil((async () => {{
\t\tconst cache = await caches.open(APP_CACHE);
\t\tawait Promise.allSettled(SHELL_PRECACHE.map((url) => cache.add(url)));
\t\tawait self.skipWaiting();
\t}})());
}});

self.addEventListener('activate', (event) => {{
\tevent.waitUntil((async () => {{
\t\tconst keys = await caches.keys();
\t\tawait Promise.all(keys.filter((key) => {{
\t\t\tif (key.startsWith(APP_PREFIX) && key !== APP_CACHE) return true;
\t\t\tif (key.startsWith(ENGINE_PREFIX) && key !== ENGINE_CACHE) return true;
\t\t\tif (key.startsWith(LEGACY_PREFIX)) return true;
\t\t\treturn false;
\t\t}}).map((key) => caches.delete(key)));
\t\tawait self.clients.claim();
\t}})());
}});

function getFileName(urlStr) {{
\ttry {{
\t\tconst u = new URL(urlStr);
\t\tconst parts = u.pathname.split('/');
\t\treturn parts[parts.length - 1] || '';
\t}} catch (_e) {{
\t\treturn '';
\t}}
}}

async function fetchWithTimeout(request, opts, timeoutMs) {{
\tconst controller = new AbortController();
\tconst tid = setTimeout(() => controller.abort(), timeoutMs);
\ttry {{
\t\tconst reqOpts = Object.assign({{}}, opts, {{ signal: controller.signal }});
\t\treturn await fetch(request, reqOpts);
\t}} finally {{
\t\tclearTimeout(tid);
\t}}
}}

async function networkFirstHtml(event) {{
\tconst cache = await caches.open(APP_CACHE);
\ttry {{
\t\tconst res = await fetchWithTimeout(event.request.url, {{ cache: 'no-store' }}, 3000);
\t\tif (res && res.ok) {{
\t\t\tcache.put('index.html', res.clone());
\t\t\treturn res;
\t\t}}
\t}} catch (_e) {{}}
\tconst cached = (await cache.match('index.html')) || (await cache.match(event.request));
\tif (cached) return cached;
\tconst offline = await cache.match(OFFLINE_URL);
\treturn offline || fetch(event.request);
}}

async function cacheFirstHtml(event) {{
\tconst cache = await caches.open(APP_CACHE);
\tconst cached = (await cache.match('index.html')) || (await cache.match(event.request));
\tif (cached) return cached;
\treturn networkFirstHtml(event);
}}

async function cacheFirst(cacheName, request) {{
\tconst cache = await caches.open(cacheName);
\tconst cached = await cache.match(request);
\tif (cached) return cached;
\tconst res = await fetch(request);
\tif (res && res.ok) {{
\t\tcache.put(request, res.clone());
\t}}
\treturn res;
}}

async function handlePckFetch(event) {{
\tconst cache = await caches.open(APP_CACHE);
\tif (!pckNeedsRefresh) {{
\t\tconst cached = await cache.match('index.pck');
\t\tif (cached) return cached;
\t}}
\ttry {{
\t\tconst res = await fetch(event.request.url, {{ cache: 'no-store' }});
\t\tif (res && res.ok) {{
\t\t\tpckNeedsRefresh = false;
\t\t\tcache.put('index.pck', res.clone());
\t\t\treturn res;
\t\t}}
\t}} catch (_e) {{
\t\tconst fallback = await cache.match('index.pck');
\t\tif (fallback) return fallback;
\t\tthrow _e;
\t}}
\treturn fetch(event.request);
}}

self.addEventListener('fetch', (event) => {{
\tif (event.request.method !== 'GET') return;
\ttry {{
\t\tif (new URL(event.request.url).origin !== self.location.origin) return;
\t}} catch (_e) {{
\t\treturn;
\t}}
\tconst isNavigate = event.request.mode === 'navigate';
\tconst file = getFileName(event.request.url);
\tif (file === 'version.json') return;

\tif (isNavigate || file === '' || file === 'index.html') {{
\t\tconst hasBust = event.request.url.includes('?v=') || event.request.url.includes('&v=');
\t\tevent.respondWith(hasBust ? networkFirstHtml(event) : cacheFirstHtml(event));
\t\treturn;
\t}}
\tif (ENGINE_FILES.includes(file)) {{
\t\tevent.respondWith(cacheFirst(ENGINE_CACHE, file));
\t\treturn;
\t}}
\tif (file === 'index.pck') {{
\t\tevent.respondWith(handlePckFetch(event));
\t\treturn;
\t}}
\tif (APP_ASSET_FILES.includes(file)) {{
\t\tevent.respondWith(cacheFirst(APP_CACHE, file));
\t\treturn;
\t}}
}});

self.addEventListener('message', (event) => {{
\tconst data = event.data;
\tif (data && typeof data === 'object' && data.type === 'invalidate-pck') {{
\t\tpckNeedsRefresh = true;
\t\tevent.waitUntil((async () => {{
\t\t\tconst keys = await caches.keys();
\t\t\tawait Promise.all(keys.filter((k) => k.startsWith(APP_PREFIX)).map(async (k) => {{
\t\t\t\tconst c = await caches.open(k);
\t\t\t\tawait c.delete('index.pck');
\t\t\t}}));
\t\t\tif (event.ports && event.ports[0]) {{
\t\t\t\tevent.ports[0].postMessage({{ ok: true }});
\t\t\t}}
\t\t}})());
\t\treturn;
\t}}
\tif (event.origin && event.origin !== self.origin) {{
\t\treturn;
\t}}
\tconst msg = data || '';
\tif (msg === 'claim') {{
\t\tself.skipWaiting().then(() => self.clients.claim());
\t}} else if (msg === 'clear') {{
\t\tcaches.delete(APP_CACHE);
\t\tcaches.delete(ENGINE_CACHE);
\t}} else if (msg === 'update') {{
\t\tself.skipWaiting().then(() => self.clients.claim()).then(() => self.clients.matchAll()).then((all) => all.forEach((c) => c.navigate(c.url)));
\t}}
}});
"""

    with open(VERSION_PATH, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"pckHash": pck_hash, "wasmHash": wasm_hash}, f, indent=2)
        f.write("\n")

    with open(SW_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write(sw_code)

    print(f"FINALIZED WEB EXPORT: WASM_HASH={wasm_hash}  PCK_HASH={pck_hash}")
    print(f"  version.json: {VERSION_PATH}")
    print(f"  index.wasm: {os.path.getsize(WASM_PATH)/1024/1024:.2f} MB")
    print(f"  index.pck:  {os.path.getsize(PCK_PATH)/1024/1024:.2f} MB")


if __name__ == "__main__":
    main()
