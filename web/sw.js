// Service Worker for Quran Tarteel (ترتيل القران)
// Provides complete offline caching, dynamic caching, and Cross-Origin Isolation (COOP/COEP) for WebAssembly.

// TODO: Update PWA cache name prefixes alongside web/scripts/update_cache_version.js when migrating branding keys.
const CACHE_NAME = 'recite-quran-pwa-v27-1796602054';
const PERMANENT_CACHE_NAME = 'recite-quran-permanent-assets';

const STATIC_PRECACHE = [
  './',
  'index.html',
  'manifest.json',
  'startup/startup-logo.webp',
  'startup/title.woff2',
  'startup/verse.woff2',
  'startup/status.woff2',
  'icons/launcher-v2-favicon-16.png',
  'icons/launcher-v2-favicon-32.png',
  'icons/launcher-v2-favicon-64.png',
  'icons/launcher-v2-apple-touch.png',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
  'icons/launcher-v2-192.png',
  'icons/launcher-v2-512.png',
  'icons/launcher-v2-maskable-192.png',
  'icons/launcher-v2-maskable-512.png',
  'js/pwa_install.js',
  'js/qvp.js',
  'flutter_bootstrap.js',
  'flutter.js',
  'main.dart.js',
  'version.json',
  'canvaskit/canvaskit.js',
  'canvaskit/canvaskit.wasm',
  'canvaskit/chromium/canvaskit.wasm',
  'assets/AssetManifest.bin',
  'assets/AssetManifest.bin.json',
  'assets/FontManifest.json',
  'assets/NOTICES',
  'assets/assets/fonts/Cairo-Regular.ttf',
  'assets/assets/fonts/Cairo-Medium.ttf',
  'assets/assets/fonts/Cairo-SemiBold.ttf',
  'assets/assets/fonts/Cairo-Bold.ttf',
  'assets/fonts/MaterialIcons-Regular.otf',
  'assets/assets/icon/app_icon.png',
  'assets/packages/qvp_flutter/assets/wasm/qvp_ffi.wasm',
  'assets/packages/record_web/assets/js/record.worklet.js',
  'assets/packages/wakelock_plus/assets/no_sleep.js',
  'assets/shaders/ink_sparkle.frag',
  'assets/shaders/stretch_effect.frag'
];

// Quran Lab's hosted web SDK loader. The Flutter page loads it as a
// cross-origin <script> on every start, even when the model is already
// downloaded, and the SDK's offline contract requires the page's own service
// worker to keep it: "Offline, after one online start, works when your page
// itself loads offline (its own service worker keeps the page and the script)."
// All five hosts answer a CORS fetch with `Access-Control-Allow-Origin: *`.
const QURANLAB_LOADER_URLS = [
  'https://web.quranlab.ai/4/loader.js',
  'https://web2.quranlab.ai/4/loader.js',
  'https://web-b.tajweedformer.com/4/loader.js',
  'https://web-g.tajweedformer.com/4/loader.js',
  'https://web-a.tajweedformer.com/4/loader.js'
];
const QURANLAB_LOADER_HOSTS = new Set(
  QURANLAB_LOADER_URLS.map((url) => new URL(url).origin)
);
// A dead host must never hold the install open: the next online start can
// still cache it, while the first host alone is enough for offline use.
const QURANLAB_LOADER_TIMEOUT_MS = 8000;

// Fetches a request with a bound and stores a successful response in the cache.
// Returns the network response; callers handle failures.
function fetchAndCache(cache, request, timeoutMs) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  return fetch(request, { signal: controller.signal })
    .then((res) => {
      if (!res || !res.ok) return res;
      return cache.put(request, res.clone()).then(
        () => res,
        () => res
      );
    })
    .finally(() => clearTimeout(timer));
}

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(
    caches.open(CACHE_NAME).then(async (cache) => {
      // Precache in batches of 4 to prevent QUIC stream congestion
      const batchSize = 4;
      for (let i = 0; i < STATIC_PRECACHE.length; i += batchSize) {
        const batch = STATIC_PRECACHE.slice(i, i + batchSize);
        await Promise.allSettled(
          batch.map((url) =>
            cache.add(url).catch((err) =>
              console.warn('[SW] Precache skipped:', url, err)
            )
          )
        );
      }

      // Keep the Quran Lab loader across restarts (including offline starts).
      // These are cross-origin CORS requests; a failed host must not fail the
      // install because the SDK can fall back to another one.
      await Promise.allSettled(
        QURANLAB_LOADER_URLS.map((url) =>
          fetchAndCache(cache, url, QURANLAB_LOADER_TIMEOUT_MS).catch((err) =>
            console.warn('[SW] Quran Lab loader precache skipped:', url, err)
          )
        )
      );
    })
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(
        keys
          .filter((k) => k !== CACHE_NAME && !k.includes('permanent'))
          .map((k) => caches.delete(k))
      )
    ).then(() => self.clients.claim())
  );
});

function addCoopCoepHeaders(response) {
  if (!response || response.status !== 200 || response.type === 'opaque' || response.bodyUsed) {
    return response;
  }
  if (response.headers.get('Cross-Origin-Opener-Policy') === 'same-origin' &&
      !response.headers.has('Cross-Origin-Embedder-Policy')) {
    return response;
  }
  try {
    const headers = new Headers(response.headers);
    headers.set('Cross-Origin-Opener-Policy', 'same-origin');
    headers.delete('Cross-Origin-Embedder-Policy');
    headers.set('Cross-Origin-Resource-Policy', 'cross-origin');

    return new Response(response.body, {
      status: response.status,
      statusText: response.statusText,
      headers
    });
  } catch (_) {
    return response;
  }
}

function ensureWasmMime(response, url) {
  if (!response || response.type === 'opaque' || response.bodyUsed) return response;
  if (url.pathname.endsWith('.wasm')) {
    if (response.headers.get('Content-Type') !== 'application/wasm') {
      try {
        const headers = new Headers(response.headers);
        headers.set('Content-Type', 'application/wasm');
        return new Response(response.body, {
          status: response.status,
          statusText: response.statusText,
          headers
        });
      } catch (_) {
        return response;
      }
    }
  }
  return response;
}

self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;

  const url = new URL(event.request.url);

  // Quran Lab's hosted loader: serve it from cache first (stale-while-
  // revalidate) so recording can start without waiting on the network and can
  // start at all when the page is offline. Without this the SDK fetches the
  // script again on every client creation, because app requests never reach
  // the service worker's same-origin cache below.
  if (QURANLAB_LOADER_HOSTS.has(url.origin) &&
      url.pathname.endsWith('/loader.js')) {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE_NAME);
      const cached = await cache.match(event.request);
      const network = fetchAndCache(
        cache,
        event.request,
        QURANLAB_LOADER_TIMEOUT_MS
      ).catch(() => null);
      // Let the background refresh finish even when the cached copy is served
      // immediately; otherwise closing the page right after a start can abort
      // the update and leave a stale loader cached.
      event.waitUntil(network.then(() => {}).catch(() => {}));
      if (cached) return cached;
      const fresh = await network;
      return fresh || Response.error();
    })());
    return;
  }

  // Never intercept other cross-origin requests (CDN, external SDK loaders/APIs)
  if (url.origin !== self.location.origin) return;

  // Model download endpoint is saved directly to IndexedDB
  if (url.pathname.includes('/download-model')) return;

  // On-demand Mushaf QVP pages from same-origin proxy are cached directly in IndexedDB
  if (url.pathname.startsWith('/api/qvp')) return;

  // Hard reload (Ctrl+F5 / Cmd+Shift+R): bypass cache, fetch latest from network, and update cache
  if (event.request.cache === 'reload' || event.request.headers.get('cache-control')?.includes('no-cache')) {
    event.respondWith(
      fetch(event.request)
        .then((res) => {
          if (res && res.status === 200) {
            const clone = res.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(event.request, clone));
          }
          return ensureWasmMime(addCoopCoepHeaders(res), url);
        })
        .catch(async () => {
          const cached = await caches.match(event.request, { ignoreSearch: true });
          return cached ? ensureWasmMime(addCoopCoepHeaders(cached), url) : Response.error();
        })
    );
    return;
  }

  // 1. Navigation requests & entry bootstrap scripts: Network First, fallback to cached
  const isBootstrapOrVersion = url.pathname.endsWith('/flutter_bootstrap.js') ||
    url.pathname.endsWith('/main.dart.js') ||
    url.pathname.endsWith('/version.json') ||
    url.pathname.endsWith('/manifest.json') ||
    url.pathname.endsWith('/pwa_install.js');

  if (event.request.mode === 'navigate' || isBootstrapOrVersion) {
    event.respondWith(
      fetch(event.request)
        .then((res) => {
          if (res && res.status === 200) {
            const clone = res.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(event.request, clone));
          }
          return addCoopCoepHeaders(res);
        })
        .catch(async () => {
          const cleanPath = url.pathname.replace(/^\//, '');
          const cached = (await caches.match(event.request, { ignoreSearch: true })) ||
            (await caches.match(cleanPath, { ignoreSearch: true })) ||
            (await caches.match('index.html')) ||
            (await caches.match('./'));
          return cached ? addCoopCoepHeaders(cached) : Response.error();
        })
    );
    return;
  }

  // 2. Static assets: Cache First, fallback to Network with dynamic caching
  event.respondWith(
    caches.match(event.request, { ignoreSearch: true }).then((cached) => {
      if (cached) return ensureWasmMime(cached, url);

      return fetch(event.request).then((res) => {
        if (res && res.status === 200) {
          const clone = res.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(event.request, clone));
        }
        return ensureWasmMime(res, url);
      }).catch(async () => {
        const cleanPath = url.pathname.replace(/^\//, '');
        const fallback = (await caches.match(cleanPath, { ignoreSearch: true })) ||
          (await caches.match(url.pathname, { ignoreSearch: true }));
        return fallback ? ensureWasmMime(fallback, url) : Response.error();
      });
    })
  );
});
