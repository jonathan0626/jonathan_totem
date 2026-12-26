'use strict';

const hud = document.getElementById('status');
const label = document.getElementById('label');
const time = document.getElementById('time');
const fill = document.getElementById('fill');
let timer;
let progress;

function clear() {
  clearTimeout(timer);
  progress?.cancel();
  progress = undefined;
  hud.hidden = true;
}

function display(data) {
  if (data?.action === 'hide') return clear();
  if (data?.action !== 'protect' && data?.action !== 'cooldown') return;
  const { duration, remaining } = data;
  if (!Number.isFinite(duration) || duration <= 0 || !Number.isFinite(remaining)) return;
  clear();
  if (remaining <= 0) return;

  const ms = Math.min(remaining, duration);
  const end = performance.now() + ms;
  const cooling = data.action === 'cooldown';
  hud.className = cooling ? 'cooldown' : 'protect';
  label.textContent = cooling ? '圖騰冷卻' : '圖騰守護';
  hud.hidden = false;
  const reduced = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
  if (!reduced && typeof fill.animate === 'function') {
    progress = fill.animate([
      { transform: 'scaleX(' + (ms / duration) + ')' },
      { transform: 'scaleX(0)' }
    ], { duration: ms, fill: 'forwards' });
  }

  // Recalculate from elapsed time so a stalled frame never extends the timer.
  function tick() {
    const left = end - performance.now();
    if (left <= 0) return clear();
    if (!progress) fill.style.transform = 'scaleX(' + (left / duration) + ')';
    const seconds = Math.ceil(left / 1000);
    const mm = String(Math.floor(seconds / 60)).padStart(2, '0');
    const ss = String(seconds % 60).padStart(2, '0');
    time.textContent = mm + ':' + ss;
    timer = setTimeout(tick, Math.ceil(left - (seconds - 1) * 1000));
  }
  tick();
}

window.addEventListener('message', event => display(event.data));

async function ready(retries = 3) {
  try {
    const response = await fetch('https://' + GetParentResourceName() + '/ready', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{}'
    });
    if (!response.ok) throw new Error('HUD startup failed');
  } catch {
    if (retries) setTimeout(() => ready(retries - 1), 500);
  }
}

if (typeof GetParentResourceName === 'function') ready();
