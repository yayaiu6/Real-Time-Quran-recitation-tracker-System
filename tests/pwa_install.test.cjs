const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { test } = require('node:test');
const { runInNewContext } = require('node:vm');

const source = readFileSync('web/js/pwa_install.js', 'utf8');
const iphone = 'iPhone Version/26.0 Safari/604.1';

function lockManager() {
  let pending = Promise.resolve();
  return { request: (_, callback) => (pending = pending.then(callback)) };
}

function browser({ ua = '', platform = '', touches = 0, standalone = false,
                   mode = 'browser', session = new Map(), local = new Map(),
                   locks = lockManager(), writesBlocked = false } = {}) {
  const events = new Map();
  const window = {
    matchMedia: query => ({ matches: query === `(display-mode: ${mode})` }),
    addEventListener: (name, listener) => events.set(name, listener),
  };
  const location = { hostname: 'localhost', search: '?source=pwa' };
  const navigator = { userAgent: ua, platform, maxTouchPoints: touches, standalone, locks };
  const sessionStorage = {
    getItem: key => session.get(key),
    setItem: (key, value) => session.set(key, value),
  };
  Object.assign(window, { location, navigator });
  const localStorage = {
    getItem: key => local.get(key) ?? null,
    setItem: (key, value) => {
      if (writesBlocked) throw new Error('Storage denied');
      local.set(key, value);
    },
  };
  runInNewContext(source, { window, location, navigator, sessionStorage, localStorage });
  return { api: window.quranInstall, emit: (name, event) => events.get(name)?.(event) };
}

test('Apple browser variants and embedded hints do not depend on the launch query', () => {
  assert.equal(browser({ ua: iphone }).api.platform, 'iphone');
  assert.equal(browser({ ua: 'iPhone CriOS/140 Safari/604.1' }).api.platform, 'appleBrowser');
  assert.equal(browser({ ua: 'Macintosh Safari/605.1', platform: 'MacIntel', touches: 5 }).api.platform, 'ipad');
  assert.equal(browser({ ua: `${iphone} WhatsApp` }).api.platform, 'appleEmbedded');
  assert.equal(browser({ ua: 'iPhone AppleWebKit' }).api.platform, 'appleEmbedded');
  assert.equal(browser().api.platform, 'unknown');
  assert.equal(browser({ ua: iphone, standalone: true }).api.platform, 'standalone');
  assert.equal(browser({ ua: iphone, mode: 'standalone' }).api.platform, 'standalone');
});

test('automatic invitations stop after three sessions, while Settings stays available', async () => {
  const local = new Map();
  for (let index = 0; index < 3; index++) {
    const session = new Map();
    const { api } = browser({ ua: iphone, session, local });
    assert.equal(api.autoEligible, true);
    assert.equal(await api.markPresented(false), true);
    await api.recordDismissal();
    assert.equal(browser({ ua: iphone, session, local }).api.autoEligible, false);
  }
  const { api } = browser({ ua: iphone, local });
  assert.equal(api.autoEligible, false);
  assert.equal(api.helpAvailable, true);
  assert.equal(await api.markPresented(true), true);
  assert.deepEqual(JSON.parse(local.get('quran_install_reminders')), { shown: 3, dismissed: 3 });
});

test('manual help does not spend an invitation and closing without Not now still counts as a showing', async () => {
  const local = new Map();
  await browser({ ua: iphone, local }).api.markPresented(true);
  assert.equal(local.size, 0);
  for (let index = 0; index < 3; index++) {
    await browser({ ua: iphone, local }).api.markPresented(false);
  }
  assert.equal(browser({ ua: iphone, local }).api.autoEligible, false);
  assert.deepEqual(JSON.parse(local.get('quran_install_reminders')), { shown: 3, dismissed: 0 });
});

test('competing tabs cannot reserve the same final invitation', async () => {
  const local = new Map([['quran_install_reminders', '{"shown":2,"dismissed":1}']]);
  const locks = lockManager();
  const a = browser({ ua: iphone, local, locks }).api;
  const b = browser({ ua: iphone, local, locks }).api;
  assert.deepEqual(await Promise.all([a.markPresented(false), b.markPresented(false)]), [true, false]);
  await a.recordDismissal();
  assert.deepEqual(JSON.parse(local.get('quran_install_reminders')), { shown: 3, dismissed: 2 });
});

test('automatic invitation requires writable storage; manual help still works', async () => {
  const { api } = browser({ ua: iphone, writesBlocked: true });
  assert.equal(await api.markPresented(false), false);
  assert.equal(await api.markPresented(true), true);
});

test('startup readiness and automatic presentation are separate and session scoped', async () => {
  const session = new Map();
  const { api } = browser({ ua: iphone, session });
  let updates = 0;
  const unsubscribe = api.subscribe(() => updates++);
  assert.equal(api.ready, false);
  api.readerDidPaint();
  assert.equal(api.ready, true);
  assert.equal(api.autoEligible, true);
  await api.markPresented(false);
  assert.equal(api.autoEligible, false);
  assert.equal(browser({ ua: iphone, session }).api.autoEligible, false);
  assert.equal(browser({ ua: iphone }).api.autoEligible, true);
  unsubscribe();
  assert.equal(updates, 2);
});

test('Chromium prompts are invoked synchronously and consumed even on cancel', async () => {
  const { api, emit } = browser({ ua: 'Android Chrome/140' });
  assert.equal(api.autoEligible, false);
  let prevented = false;
  let prompted = false;
  emit('beforeinstallprompt', {
    preventDefault() { prevented = true; },
    prompt() { prompted = true; },
    userChoice: Promise.resolve({ outcome: 'dismissed' }),
  });
  assert.equal(prevented, true);
  assert.equal(api.autoEligible, true);
  const result = api.promptNative();
  assert.equal(prompted, true);
  assert.equal(api.canPrompt, false);
  assert.equal(await result, 'dismissed');
  assert.equal(await api.promptNative(), 'unavailable');
  emit('appinstalled');
  assert.equal(api.platform, 'android');
  assert.equal(api.autoEligible, false);
});
