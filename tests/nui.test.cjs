const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const vm = require('node:vm');

const source = readFileSync(join(__dirname, '..', 'html', 'app.js'), 'utf8');

function mount(reduced = false) {
  let now = 0;
  let message;
  const jobs = new Map();
  const calls = [];
  const elements = {
    status: { hidden: true }, label: {}, time: {},
    fill: {
      style: {},
      animate(frames, options) {
        return this.current = { frames, options, cancel() { this.cancelled = true; } };
      }
    }
  };
  vm.runInNewContext(source, {
    document: { getElementById: id => elements[id] },
    window: {
      matchMedia: () => ({matches: reduced}),
      addEventListener: (event, fn) => { if (event === 'message') message = fn; }
    },
    performance: { now: () => now },
    setTimeout: (fn, ms) => { jobs.set(fn, now + ms); return fn; },
    clearTimeout: fn => jobs.delete(fn),
    GetParentResourceName: () => 'sample_resource',
    fetch: async (url, options) => { calls.push([url, options.body]); return { ok: true }; }
  });
  return {
    ...elements, calls, jobs,
    send(action, duration, remaining = duration) { message({ data: {action, duration, remaining} }); },
    advance(ms) {
      now += ms;
      for (const [fn, deadline] of [...jobs]) {
        if (now >= deadline) { jobs.delete(fn); fn(); }
      }
    }
  };
}

test('reduced motion and missing animation support reuse the countdown timer', () => {
  for (const reduced of [true, false]) {
    const h = mount(reduced);
    if (!reduced) delete h.fill.animate;
    h.send('protect', 10000, 5000);
    assert.equal(h.fill.current, undefined);
    assert.equal(h.fill.style.transform, 'scaleX(0.5)');
    h.advance(3000);
    assert.equal(h.time.textContent, '00:02');
    assert.equal(h.fill.style.transform, 'scaleX(0.2)');
    assert.equal(h.jobs.size, 1);
    h.advance(2000);
    assert.equal(h.status.hidden, true);
    assert.equal(h.jobs.size, 0);
  }
});

test('synchronizes once on boot without starting a ticker', () => {
  const h = mount();
  assert.deepEqual(h.calls, [['https://sample_resource/ready', '{}']]);
  assert.equal(h.jobs.size, 0);
  assert.equal(h.status.hidden, true);
});

test('protection uses a partial second until the true deadline', () => {
  const h = mount();
  h.send('protect', 15000, 14900);
  assert.equal(h.status.hidden, false);
  assert.equal(h.label.textContent, '圖騰守護');
  assert.equal(h.time.textContent, '00:15');
  h.advance(900);
  assert.equal(h.time.textContent, '00:14');
  h.advance(13999);
  assert.equal(h.time.textContent, '00:01');
  h.advance(1);
  assert.equal(h.status.hidden, true);
  assert.equal(h.jobs.size, 0);
});

test('a delayed callback catches up after a frame stall', () => {
  const h = mount();
  h.send('cooldown', 180000);
  assert.equal(h.time.textContent, '03:00');
  h.advance(120999);
  assert.equal(h.time.textContent, '01:00');
  h.advance(1);
  assert.equal(h.time.textContent, '00:59');
  assert.equal(h.calls.length, 1);
});

test('a phase change cancels both the previous animation and timer', () => {
  const h = mount();
  h.send('protect', 15000);
  const previous = h.fill.current;
  h.send('cooldown', 180000, 90000);
  assert.ok(previous.cancelled);
  assert.equal(h.fill.current.frames[0].transform, 'scaleX(0.5)');
  assert.equal(h.fill.current.options.duration, 90000);
  assert.equal(h.status.className, 'cooldown');
  assert.equal(h.label.textContent, '圖騰冷卻');
  assert.equal(h.jobs.size, 1);
  h.advance(15000);
  assert.equal(h.time.textContent, '01:15');
  assert.equal(h.status.hidden, false);
});

test('ignores unsupported actions and malformed timing', () => {
  const h = mount();
  h.send('protect', 15000);
  h.send('unknown', 60000);
  h.send('cooldown', 0);
  h.send('cooldown', 2000, NaN);
  h.send('cooldown', Infinity);
  h.send('cooldown', 15000, '12000');
  assert.equal(h.time.textContent, '00:15');
  assert.equal(h.status.className, 'protect');
  assert.equal(h.jobs.size, 1);
});

test('hiding a running view is idempotent and releases callbacks', () => {
  const h = mount();
  h.send('protect', 15000);
  h.send('hide');
  h.send('hide');
  assert.equal(h.status.hidden, true);
  assert.ok(h.fill.current.cancelled);
  assert.equal(h.jobs.size, 0);
  h.advance(25000);
  assert.equal(h.status.hidden, true);
});

test('clamps a late sync and clears an expired phase', () => {
  const h = mount();
  h.send('protect', 15000, 17000);
  assert.equal(h.time.textContent, '00:15');
  assert.equal(h.fill.current.frames[0].transform, 'scaleX(1)');
  h.send('protect', 15000, 0);
  assert.equal(h.status.hidden, true);
  assert.equal(h.jobs.size, 0);
});

test('rapid resyncs keep only the newest countdown', () => {
  const h = mount();
  for (let n = 100; n > 0; n--) h.send('cooldown', 100000, n * 1000);
  assert.equal(h.jobs.size, 1);
  assert.equal(h.time.textContent, '00:01');
  h.advance(1500);
  assert.equal(h.status.hidden, true);
  assert.equal(h.jobs.size, 0);
});
