// The proof: drives the harness page in headless Chromium against a running
// bridge (`mix run harness/bridge.exs`), takes the screenshots under
// docs/screens/, and writes what it observed as JSON.
//
//     node proof.mjs [observations.json]
//
// The one value typed into the obscured field is SENTINEL below: a fixed,
// plainly fake fixture string, never a real secret and never read from the
// machine. The observations record WHETHER it was found at each place the
// proof looks, never the value itself; any captured text is written with
// the sentinel replaced by a marker.
import {chromium} from 'playwright';
import {mkdirSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const SENTINEL = 'fixture-sentinel-0000';
const MARKER = '[sentinel]';
const BASE = process.env.RA2_BRIDGE ?? 'http://127.0.0.1:8790/';
const here = dirname(fileURLToPath(import.meta.url));
const screens = join(here, '..', 'docs', 'screens');
const out = process.argv[2] ?? join(here, 'observations.json');

const scrub = text => String(text).split(SENTINEL).join(MARKER);
const carries = value => JSON.stringify(value ?? null).includes(SENTINEL);

mkdirSync(screens, {recursive: true});
const observations = {sentinelLength: SENTINEL.length, steps: []};
const note = (step, facts) => observations.steps.push({step, ...facts});

const browser = await chromium.launch();
const context = await browser.newContext({viewport: {width: 960, height: 1500}});
const page = await context.newPage();

const consoleLines = [];
page.on('console', message => consoleLines.push({type: message.type(), text: scrub(message.text())}));
page.on('pageerror', error => consoleLines.push({type: 'pageerror', text: scrub(error.message)}));

const exchanges = [];
page.on('requestfinished', async request => {
  if (!request.url().includes('/bridge/')) return;
  const response = await request.response();
  const body = (await response?.text()) ?? '';
  exchanges.push({
    route: new URL(request.url()).pathname,
    request: request.postData() ?? '',
    response: body,
  });
});

const waitForStatus = async prefix =>
  page.waitForFunction(p => document.getElementById('status').textContent.startsWith(p), prefix, {
    timeout: 20_000,
  });

// The renderer's own error and warning events, subscribed on every surface;
// only a code and whether the event carries the sentinel are kept.
await page.addInitScript(() => {
  window.__events = [];
});

const watchSurfaces = () =>
  page.evaluate(sentinel => {
    for (const surface of window.__harness.processor.model.surfacesMap.values()) {
      if (surface.__watched) continue;
      surface.__watched = true;
      const push = kind => event =>
        window.__events.push({
          kind,
          surface: surface.id,
          code: event.code,
          carries: JSON.stringify(event).includes(sentinel),
        });
      surface.onWarning.subscribe(push('warning'));
      surface.onError.subscribe(push('error'));
    }
  }, SENTINEL);

// Every place in the page the proof looks for the sentinel.
const look = () =>
  page.evaluate(async sentinel => {
    const surfaces = [...window.__harness.processor.model.surfacesMap.values()];
    const inputs = [...document.querySelectorAll('input, textarea')];
    const obscured = inputs.filter(input => input.type === 'password');
    let indexedDb = 'not readable';
    try {
      indexedDb = (await indexedDB.databases()).map(db => db.name);
    } catch (_error) {
      // left as not readable
    }
    const storage = store =>
      Object.keys(store).map(key => ({key, carries: (store.getItem(key) ?? '').includes(sentinel)}));
    return {
      surfaces: surfaces.map(surface => ({
        id: surface.id,
        dataModelCarries: JSON.stringify(surface.dataModel.get('/') ?? null).includes(sentinel),
        pinIsSentinel: surface.dataModel.get('/responses/library_pin') === sentinel,
        pinPresent: surface.dataModel.hasPath('/responses/library_pin'),
      })),
      obscuredFields: obscured.length,
      obscuredValueIsSentinel: obscured.map(input => input.value === sentinel),
      obscuredValueAttribute: obscured.map(input => input.getAttribute('value')),
      anyInputValueCarries: inputs.some(input => input.value.includes(sentinel)),
      serializedDomCarries: document.documentElement.outerHTML.includes(sentinel),
      visibleTextCarries: document.body.innerText.includes(sentinel),
      urlCarries: location.href.includes(sentinel),
      titleCarries: document.title.includes(sentinel),
      localStorage: storage(localStorage),
      sessionStorage: storage(sessionStorage),
      documentCookie: document.cookie.includes(sentinel),
      cookieCount: document.cookie ? document.cookie.split(';').length : 0,
      indexedDb,
      cacheStorage: 'caches' in window ? await caches.keys() : 'absent',
      rendererEvents: window.__events.slice(),
    };
  }, SENTINEL);

const layout = () =>
  page.evaluate(() => {
    const box = key => {
      const input = [...document.querySelectorAll('label')]
        .find(label => label.textContent.trim() === key)
        ?.parentElement.querySelector('input');
      const rect = input?.getBoundingClientRect();
      return rect && {x: Math.round(rect.x), y: Math.round(rect.y), width: Math.round(rect.width)};
    };
    const row = document.querySelector('a2ui-basic-row');
    return {
      city: box('Town or city'),
      postalCode: box('Postal code'),
      rowStyle: row?.getAttribute('style'),
      childFlex: [...(row?.children ?? [])].map(child => child.getAttribute('style')),
      rowFlexWrap: row && getComputedStyle(row).flexWrap,
      rowFlexDirection: row && getComputedStyle(row).flexDirection,
      pageScrollsSideways: document.documentElement.scrollWidth > window.innerWidth,
    };
  });

// Whether the page's JavaScript heap holds the sentinel anywhere, read from
// a heap snapshot taken after a forced garbage collection.
const cdp = await context.newCDPSession(page);
const heapCarries = async () => {
  const chunks = [];
  const collect = ({chunk}) => chunks.push(chunk);
  cdp.on('HeapProfiler.addHeapSnapshotChunk', collect);
  await cdp.send('HeapProfiler.enable');
  await cdp.send('HeapProfiler.collectGarbage');
  await cdp.send('HeapProfiler.takeHeapSnapshot', {reportProgress: false});
  cdp.off('HeapProfiler.addHeapSnapshotChunk', collect);
  return chunks.join('').includes(SENTINEL);
};

const fieldByLabel = label =>
  page.locator('label', {hasText: label}).locator('xpath=..').locator('input').first();

// 1. The first screen, drawn, before anything is typed.
await page.goto(BASE);
await waitForStatus('screen patron_details');
await watchSurfaces();
await page.screenshot({path: join(screens, '01-details-wide.png'), fullPage: true});
note('drawn', {
  status: await page.textContent('#status'),
  layout: await layout(),
  look: await look(),
  helpTextsDrawn: await page.evaluate(() =>
    [
      'We write here when a hold is ready',
      'Patrons under 13 borrow on a family card',
      'You type it with your card number',
    ].map(text => document.body.innerText.includes(text)),
  ),
  headingTags: await page.evaluate(() =>
    [...document.querySelectorAll('h1, h2, h3, h4, h5, h6')].map(h => h.tagName + ' ' + h.textContent.trim()),
  ),
  logoLoaded: await page.evaluate(() => {
    const img = document.querySelector('img');
    return img ? {src: img.getAttribute('src'), naturalWidth: img.naturalWidth} : null;
  }),
});

// 2. The same screen at a phone's width.
await page.setViewportSize({width: 360, height: 1500});
await page.screenshot({path: join(screens, '02-details-narrow.png'), fullPage: true});
note('narrow', {layout: await layout()});
await page.setViewportSize({width: 960, height: 1500});

// 3. Continue with nothing typed: the screen refuses it, and the findings
// come back as an updateDataModel for the same surface.
await page.getByRole('button', {name: 'Continue'}).click();
await waitForStatus('findings');
await page.waitForTimeout(300);
await page.screenshot({path: join(screens, '03-details-findings.png'), fullPage: true});
note('findings', {
  status: await page.textContent('#status'),
  invalidFields: await page.locator('[aria-invalid="true"]').count(),
  errorTexts: await page.locator('.a2ui-validation-errors, [class*="error"]').allTextContents(),
});

// 4. The screen filled in; the sentinel typed into the obscured field.
await fieldByLabel('First name').fill('Rosa');
await fieldByLabel('Email address').fill('rosa@example.com');
await fieldByLabel('Town or city').fill('Riverbend');
await fieldByLabel('Postal code').fill('RB4 2LT');
await fieldByLabel('Age').fill('34');
await page.locator('input[type="date"]').first().fill('1990-04-12');
await page.locator('input[type="password"]').first().fill(SENTINEL);
note('typed', {look: await look(), console: consoleLines.length, heapCarries: await heapCarries()});

// 5. Continue: the renderer's action event, through the bridge to
// submitJourney, and the next screen drawn.
const before = exchanges.length;
await page.getByRole('button', {name: 'Continue'}).click();
await waitForStatus('screen');
await page.waitForTimeout(300);
await watchSurfaces();
const submit = exchanges.slice(before).find(exchange => exchange.route === '/bridge/action');
let action = {};
try {
  action = JSON.parse(submit?.request ?? '{}');
} catch (_error) {
  // left empty
}
note('submitted', {
  status: await page.textContent('#status'),
  actionKeys: Object.keys(action).sort(),
  actionContextKeys: Object.keys(action.context ?? {}).sort(),
  actionResponseKeys: Object.keys(action.context?.responses ?? {}).sort(),
  actionResponses: action.context?.responses ?? {},
  actionCarries: carries(action),
  actionPinIsSentinel: action.context?.responses?.library_pin === SENTINEL,
  actionCarriesOutsideResponses: carries({...action, context: {...action.context, responses: null}}),
  bridgeAnswerCarries: (submit?.response ?? '').includes(SENTINEL),
  bridgeAnswerUnmapped: (() => {
    try {
      return JSON.parse(submit.response).unmapped;
    } catch (_error) {
      return null;
    }
  })(),
  bridgeAnswerMessageKinds: (() => {
    try {
      return JSON.parse(submit.response).messages.map(message => Object.keys(message).find(k => k !== 'version'));
    } catch (_error) {
      return [];
    }
  })(),
  look: await look(),
});
await page.screenshot({path: join(screens, '04-card-wide.png'), fullPage: true});
note('after-submit-heap', {heapCarries: await heapCarries()});

// 6. The second screen submitted as drawn, its single choice left at the
// value it presents: the picker holds it as a one-item list, which the
// bridge unwraps for riddler.
await page.getByRole('checkbox').last().check();
const beforeFinish = exchanges.length;
await page.getByRole('button', {name: 'Register'}).click();
await waitForStatus('done').catch(() => waitForStatus('waiting'));
await page.waitForTimeout(300);
const finish = exchanges.slice(beforeFinish).find(exchange => exchange.route === '/bridge/action');
let finishAction = {};
try {
  finishAction = JSON.parse(finish?.request ?? '{}');
} catch (_error) {
  // left empty
}
note('finished', {
  status: await page.textContent('#status'),
  actionResponses: finishAction.context?.responses ?? {},
  bridgeAnswer: (() => {
    try {
      const answer = JSON.parse(finish.response);
      return {state: answer.state, kinds: answer.messages.map(m => Object.keys(m).find(k => k !== 'version'))};
    } catch (_error) {
      return null;
    }
  })(),
  look: await look(),
  heapCarries: await heapCarries(),
});

observations.exchanges = exchanges.map(exchange => ({
  route: exchange.route,
  requestCarries: exchange.request.includes(SENTINEL),
  responseCarries: exchange.response.includes(SENTINEL),
}));
observations.console = consoleLines;
observations.consoleCarries = consoleLines.some(line => line.text.includes(MARKER));
observations.contextCookies = (await context.cookies()).map(cookie => ({
  name: cookie.name,
  carries: cookie.value.includes(SENTINEL),
}));
observations.versions = {
  chromium: browser.version(),
};

await browser.close();
writeFileSync(out, scrub(JSON.stringify(observations, null, 2)) + '\n');
console.log(`observations written to ${out}`);
