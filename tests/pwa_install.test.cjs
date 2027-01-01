const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { test } = require('node:test');
const { runInNewContext } = require('node:vm');

const source = readFileSync('web/js/pwa_install.js', 'utf8');
const iphone = 'iPhone Version/26.0 Safari/604.1';

function browser({ ua = '', platform = '', touches = 0, standalone = false,
                   mode = 'browser', session = new Map() } = {}) {
  const events = new Map();
  const window = {
    matchMedia: query => ({ matches: query === `(display-mode: ${mode})` }),
    addEventListener: (name, listener) => events.set(name, listener),
  };
  const location = { hostname: 'localhost', search: '?source=pwa' };
  const navigator = { userAgent: ua, platform, maxTouchPoints: touches, standalone };
  const sessionStorage = {
    getItem: key => session.get(key),
    setItem: (key, value) => session.set(key, value),
  };
  Object.assign(window, { location, navigator });
  runInNewContext(source, { window, location, navigator, sessionStorage });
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

test('startup readiness and automatic presentation are separate and session scoped', () => {
  const session = new Map();
  const { api } = browser({ ua: iphone, session });
  let updates = 0;
  const unsubscribe = api.subscribe(() => updates++);
  assert.equal(api.ready, false);
  api.readerDidPaint();
  assert.equal(api.ready, true);
  assert.equal(api.autoEligible, true);
  api.markPresented();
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
