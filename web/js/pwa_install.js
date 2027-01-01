// Browser capabilities and service worker ownership. Flutter owns presentation.
(function () {
  const isLoopback = ['localhost', '127.0.0.1', '[::1]'].includes(location.hostname);
  if (!isLoopback && 'serviceWorker' in navigator) {
    navigator.serviceWorker.getRegistrations().then((registrations) => {
      for (const reg of registrations) {
        const script = (reg.active || reg.installing || reg.waiting)?.scriptURL || '';
        if (script.includes('flutter_service_worker.js') || script.includes('coi-serviceworker')) {
          reg.unregister().then(() => console.log('[PWA] Cleaned up legacy service worker:', script));
        }
      }
    }).catch(() => {});

    window.registerAppServiceWorker = function () {
      navigator.serviceWorker.register('sw.js')
        .then((reg) => { if (navigator.onLine) reg.update().catch(() => {}); })
        .catch((err) => console.warn('[PWA] ServiceWorker error:', err));
    };
    window.registerAppServiceWorker();
  }

  const ua = navigator.userAgent.toLowerCase();
  const ipad = /ipad/.test(ua) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const apple = ipad || /iphone|ipod/.test(ua);
  const embedded = /fban|fbav|instagram|twitter|line\/|whatsapp|snapchat|telegram|; wv\)/.test(ua);
  const appleBrowser = /crios|fxios|opios|edgios|chrome/.test(ua);
  const platform = apple
    ? (embedded ? 'appleEmbedded' : appleBrowser ? 'appleBrowser'
      : /safari/.test(ua) ? (ipad ? 'ipad' : 'iphone') : 'appleEmbedded')
    : embedded ? 'embedded'
      : /android/.test(ua) ? 'android'
        : /chrome|chromium|edg\//.test(ua) ? 'desktop' : 'unknown';
  const modes = ['standalone', 'window-controls-overlay'].map(
    (mode) => window.matchMedia(`(display-mode: ${mode})`)
  );
  let installed = false;
  const isStandalone = () => navigator.standalone === true ||
    modes.some((mode) => mode.matches);
  let deferredPrompt = null;
  let ready = window.quranReaderPainted === true;
  let presented = false;
  const sessionKey = 'quran_install_presented';
  const reminderKey = 'quran_install_reminders';
  const reminderLimit = 3;
  let automaticInvitation = false;
  function readReminders() {
    try {
      const saved = JSON.parse(localStorage.getItem(reminderKey));
      if (Number.isInteger(saved?.shown) && Number.isInteger(saved?.dismissed)) {
        return saved;
      }
      return { shown: 0, dismissed: 0 };
    } catch (_) { return null; }
  }
  function saveReminders(value) {
    try {
      localStorage.setItem(reminderKey, JSON.stringify(value));
      return true;
    } catch (_) { return false; }
  }
  try { presented = sessionStorage.getItem(sessionKey) === 'true'; } catch (_) {}
  const listeners = new Set();
  const notify = () => listeners.forEach((listener) => listener());
  modes.forEach((mode) => mode.addEventListener?.('change', notify));
  window.document?.addEventListener('visibilitychange', notify);

  window.quranInstall = {
    get platform() { return isStandalone() ? 'standalone' : platform; },
    get helpAvailable() { return !installed && !isStandalone(); },
    get ready() { return ready; },
    get canPrompt() { return !installed && !isStandalone() && deferredPrompt !== null; },
    get autoEligible() {
      return !installed && !isStandalone() && !presented &&
        !!navigator.locks && (readReminders()?.shown ?? reminderLimit) < reminderLimit &&
        !window.document?.hidden && (apple || embedded || deferredPrompt !== null);
    },
    safeInset(side) {
      return parseFloat(getComputedStyle(document.documentElement)
        .getPropertyValue(`--install-safe-${side}`)) || 0;
    },
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    readerDidPaint() {
      ready = true;
      notify();
    },
    // Session storage survives refreshes in this tab. A restored or duplicated
    // tab may carry it too. Only automatic presentations spend the budget.
    async markPresented(manual, canPresent = () => true) {
      const claim = () => {
        if (!canPresent()) return false;
        if (!manual) {
          if (!this.autoEligible) return false;
          const current = readReminders();
          if (!current || !saveReminders({ ...current, shown: current.shown + 1 })) return false;
        }
        automaticInvitation = !manual;
        presented = true;
        try { sessionStorage.setItem(sessionKey, 'true'); } catch (_) {}
        notify();
        return true;
      };
      if (manual) return claim();
      // Serialize reservations and dismissals across tabs. If a durable
      // reservation is unavailable, leave the manual Settings path available.
      try { return await navigator.locks?.request(reminderKey, claim) ?? false; }
      catch (_) { return false; }
    },
    async recordDismissal() {
      if (!automaticInvitation) return;
      automaticInvitation = false;
      try {
        await navigator.locks.request(reminderKey, () => {
          const current = readReminders();
          if (current) saveReminders({ ...current, dismissed: current.dismissed + 1 });
        });
      } catch (_) {}
    },
    async promptNative() {
      if (!this.canPrompt) return 'unavailable';
      const event = deferredPrompt;
      deferredPrompt = null;
      try {
        // Call before any await, while the click still has user activation.
        const prompt = event.prompt();
        notify();
        const [, choice] = await Promise.all([prompt, event.userChoice]);
        if (choice.outcome === 'accepted') installed = true;
        notify();
        return choice.outcome;
      } catch (_) {
        notify();
        return 'unavailable';
      }
    },
  };

  window.addEventListener('beforeinstallprompt', (event) => {
    if (installed || isStandalone()) return;
    event.preventDefault();
    deferredPrompt = event;
    notify();
  });
  window.addEventListener('appinstalled', () => {
    installed = true;
    deferredPrompt = null;
    notify();
  });
  if (window.document) window.dispatchEvent(new Event('quran-install-bridge-ready'));
})();
