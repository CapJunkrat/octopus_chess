/* Shared code for the tutorial demos (tutorial_v2.html, puzzles.html):
   sprites, pure rules (Engine), the board view with its guide marks, progress bar, sound, toast.
   Pages add their own script data and controller. Mirrors godot/scripts (core/game_rules.gd,
   board/board.gd + board_marks.gd). */

/* ===== Sprites: octopus (colours from --b / --bd), pointing hand, trophy ===== */
document.body.insertAdjacentHTML('afterbegin', `<svg width="0" height="0" style="position:absolute" aria-hidden="true">
  <defs>
    <symbol id="octo" viewBox="0 0 100 100">
      <g fill="none" stroke-linecap="round">
        <g stroke="var(--bd)" stroke-width="12">
          <path d="M30 60 C22 72 14 70 9 80"/><path d="M41 66 C39 80 31 82 28 92"/>
          <path d="M59 66 C61 80 69 82 72 92"/><path d="M70 60 C78 72 86 70 91 80"/>
        </g>
        <g stroke="var(--b)" stroke-width="7.5">
          <path d="M30 60 C22 72 14 70 9 80"/><path d="M41 66 C39 80 31 82 28 92"/>
          <path d="M59 66 C61 80 69 82 72 92"/><path d="M70 60 C78 72 86 70 91 80"/>
        </g>
      </g>
      <path d="M50 12 C75 12 84 31 84 47 C84 64 71 71 50 71 C29 71 16 64 16 47 C16 31 25 12 50 12Z" fill="var(--b)" stroke="var(--bd)" stroke-width="3.5"/>
      <ellipse cx="36" cy="26" rx="9" ry="5" fill="#fff" opacity=".4" transform="rotate(-24 36 26)"/>
      <ellipse cx="39" cy="45" rx="8.5" ry="10" fill="#fff"/><ellipse cx="61" cy="45" rx="8.5" ry="10" fill="#fff"/>
      <circle cx="40.5" cy="47.5" r="5.2" fill="#1B2140"/><circle cx="62.5" cy="47.5" r="5.2" fill="#1B2140"/>
      <circle cx="42.6" cy="44.8" r="1.9" fill="#fff"/><circle cx="64.6" cy="44.8" r="1.9" fill="#fff"/>
      <ellipse cx="27" cy="57" rx="5.5" ry="3.2" fill="#FF9DB4" opacity=".75"/><ellipse cx="73" cy="57" rx="5.5" ry="3.2" fill="#FF9DB4" opacity=".75"/>
      <path d="M46 59 Q50 63.5 54 59" fill="none" stroke="#1B2140" stroke-width="2.6" stroke-linecap="round"/>
    </symbol>
    <!-- Pointing hand: fingertip at (18,2). Drawn twice: thick dark outline, then white fill. -->
    <g id="handShape">
      <rect x="11" y="2" width="14" height="38" rx="7"/>
      <rect x="23" y="22" width="12" height="22" rx="6"/>
      <rect x="33" y="25" width="11" height="20" rx="5.5"/>
      <rect x="42" y="29" width="10" height="17" rx="5"/>
      <rect x="11" y="32" width="41" height="30" rx="14"/>
      <ellipse cx="10" cy="44" rx="7" ry="12" transform="rotate(-28 10 44)"/>
    </g>
    <symbol id="hand" viewBox="-4 -2 66 72">
      <use href="#handShape" fill="#143F46" stroke="#143F46" stroke-width="7" stroke-linejoin="round"/>
      <use href="#handShape" fill="#FFFFFF"/>
      <path d="M29 40v5M38.5 42v5M47 44v4" stroke="#143F46" stroke-opacity=".35" stroke-width="2" stroke-linecap="round"/>
      <rect x="14" y="5" width="4" height="10" rx="2" fill="#143F46" opacity=".12"/>
    </symbol>
    <symbol id="trophy" viewBox="0 0 100 100">
      <path d="M28 24 H14 C14 44 22 52 34 52 M72 24 H86 C86 44 78 52 66 52" fill="none" stroke="#143F46" stroke-width="6" stroke-linecap="round"/>
      <path d="M26 12 H74 V34 C74 54 63 66 50 66 C37 66 26 54 26 34 Z" fill="#FFC845" stroke="#143F46" stroke-width="4" stroke-linejoin="round"/>
      <rect x="43" y="64" width="14" height="13" fill="#E09A12" stroke="#143F46" stroke-width="4"/>
      <rect x="29" y="76" width="42" height="13" rx="4" fill="#FFC845" stroke="#143F46" stroke-width="4"/>
      <ellipse cx="38" cy="30" rx="4" ry="10" fill="#fff" opacity=".55"/>
      <path d="M50 24 l4 8 9 1 -7 6 2 9 -8 -5 -8 5 2 -9 -7 -6 9 -1z" fill="#fff" opacity=".8"/>
    </symbol>
  </defs>
</svg>`);

/* ===== Pure rules (no DOM), same as game_rules.gd ===== */
const Engine = (() => {
  const MAX_WAVE = 600;
  function makeBoard(rows, cols) {
    const N = rows * cols, CRIT = new Int8Array(N), NB = [];
    for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
      const list = [];
      if (r > 0) list.push((r - 1) * cols + c);
      if (r < rows - 1) list.push((r + 1) * cols + c);
      if (c > 0) list.push(r * cols + c - 1);
      if (c < cols - 1) list.push(r * cols + c + 1);
      const i = r * cols + c;
      NB[i] = list; CRIT[i] = list.length;
    }
    return { rows, cols, N, CRIT, NB };
  }
  const newState = B => ({ owner: new Int8Array(B.N).fill(-1), count: new Int16Array(B.N) });
  const clone = st => ({ owner: st.owner.slice(), count: st.count.slice() });
  const legal = (st, p, i) => st.owner[i] === -1 || st.owner[i] === p;
  function total(st, p) { let s = 0; for (let i = 0; i < st.owner.length; i++) if (st.owner[i] === p) s += st.count[i]; return s; }
  function hasAny(st, p) { for (let i = 0; i < st.owner.length; i++) if (st.owner[i] === p) return true; return false; }
  function seeded(B, seed) {
    const st = newState(B);
    for (const [i, p, n] of seed || []) { st.owner[i] = p; st.count[i] = n; }
    return st;
  }
  function waveStep(B, st, frontier) {
    const seen = new Uint8Array(B.N), boom = [];
    for (const i of frontier) if (!seen[i]) { seen[i] = 1; if (st.count[i] >= B.CRIT[i]) boom.push(i); }
    if (!boom.length) return null;
    const hits = [];
    for (const i of boom) {
      st.count[i] -= B.CRIT[i];
      if (st.count[i] === 0) st.owner[i] = -1;
      for (const j of B.NB[i]) hits.push(j);
    }
    return { boom, hits };
  }
  function applyHits(st, p, hits) {
    const flipped = new Set();
    for (const j of hits) {
      if (st.owner[j] !== -1 && st.owner[j] !== p) flipped.add(j);
      st.owner[j] = p; st.count[j]++;
    }
    return flipped;
  }
  // Whole move without animation. movesAfter = placements including this one (wins count from 2).
  function simMove(B, st, i, p, movesAfter) {
    st.owner[i] = p; st.count[i]++;
    let frontier = [i], w = 0;
    while (w < MAX_WAVE) {
      const s = waveStep(B, st, frontier);
      if (!s) break;
      w++;
      applyHits(st, p, s.hits);
      if (movesAfter >= 2 && !hasAny(st, 1 - p)) return { win: true, waves: w };
      frontier = s.boom.concat(s.hits);
    }
    return { win: false, waves: w };
  }
  // Practice partner built to lose (tutorChoose in game_rules.gd).
  function tutorChoose(B, st, p, movesSoFar, rnd = Math.random) {
    const q = 1 - p, enBefore = total(st, q), early = movesSoFar < 6;
    let best = -Infinity, bestI = -1;
    for (let i = 0; i < B.N; i++) {
      if (!legal(st, p, i)) continue;
      const s1 = clone(st);
      const r = simMove(B, s1, i, p, movesSoFar + 1);
      let score = r.win ? -1e6 : -(enBefore - total(s1, q)) * 10;
      let nearCharged = false, nearPlayer = false;
      for (const j of B.NB[i]) {
        if (s1.owner[j] === q) nearPlayer = true;
        if (s1.owner[j] === q && s1.count[j] === B.CRIT[j] - 1) nearCharged = true;
      }
      if (early) {
        if (nearCharged) score -= 6;
        if (!nearPlayer) score += 2;
        if (st.owner[i] === -1) score += 2;
      } else if (nearCharged) score += 4;
      if (s1.owner[i] === p && s1.count[i] === B.CRIT[i] - 1) score -= 2;
      score += rnd() * 3;
      if (score > best) { best = score; bestI = i; }
    }
    return bestI;
  }
  return { MAX_WAVE, makeBoard, newState, clone, legal, total, hasAny, seeded, waveStep, applyHits, simMove, tutorChoose };
})();

/* ===== Small helpers ===== */
const $ = id => document.getElementById(id);
const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
const sleep = ms => new Promise(r => setTimeout(r, ms));

function starPath(cx, cy, r1, r2, n) {
  let d = '';
  for (let k = 0; k < n * 2; k++) {
    const r = k % 2 ? r2 : r1, a = -Math.PI / 2 + k * Math.PI / n;
    d += (k ? 'L' : 'M') + (cx + r * Math.cos(a)).toFixed(1) + ' ' + (cy + r * Math.sin(a)).toFixed(1);
  }
  return d + 'Z';
}
const STAR = starPath(50, 50, 50, 24, 8);

// Straight arrow from (x1,y1) to (x2,y2): shaft path and head path, head length h.
function arrow(x1, y1, x2, y2, h) {
  const L = Math.hypot(x2 - x1, y2 - y1), ux = (x2 - x1) / L, uy = (y2 - y1) / L, px = -uy, py = ux;
  const bx = x2 - ux * h, by = y2 - uy * h, f = n => n.toFixed(1);
  return {
    line: `M${f(x1)} ${f(y1)}L${f(bx + ux * 1)} ${f(by + uy * 1)}`,
    head: `M${f(x2)} ${f(y2)}L${f(bx + px * h * .75)} ${f(by + py * h * .75)}L${f(bx - px * h * .75)} ${f(by - py * h * .75)}Z`,
  };
}
// Octopus inside an SVG pictogram: cls 'r' or 'b'.
const picOcto = (cls, x, y, s, extra = '') => `<g class="${cls}" ${extra}><use href="#octo" x="${x}" y="${y}" width="${s}" height="${s}"/></g>`;
const FAT_ARROW = x => `<path class="pbig" d="M${x} 17h12v-7l14 14-14 14v-7h-12z"/>`;

let toastT = 0;
function toast(msg) {
  const el = $('toast'); el.textContent = msg; el.classList.add('show');
  clearTimeout(toastT); toastT = setTimeout(() => el.classList.remove('show'), 2200);
}

/* ===== Board view: cells, capacity slots, guide marks (ring, hand, arrows), effects. No decisions. ===== */
const BoardView = (() => {
  const grid = $('grid'), stage = $('stage'), app = $('app');
  const LAYOUT = { 1: [[14, 12, 72]], 2: [[1, 26, 58], [41, 20, 58]], 3: [[25, 1, 50], [2, 45, 50], [48, 45, 50]] };
  let B = null, cells = [], fx, marks, comboEl, cellPx = 96, gapPx = 6, mark = null;

  function octoMarkup(n) {
    if (n <= 0) return '';
    let s = '';
    LAYOUT[Math.min(n, 3)].forEach(([x, y, w], k) => { s += `<g class="o o${k}"><use href="#octo" x="${x}" y="${y}" width="${w}" height="${w}"/></g>`; });
    if (n > 3) s += `<g class="badge"><circle cx="84" cy="16" r="14"/><text x="84" y="21.5">${n}</text></g>`;
    return s;
  }
  function build(board) {
    B = board; grid.innerHTML = ''; cells = [];
    grid.style.setProperty('--cols', B.cols);
    gapPx = B.cols > 4 ? 5 : 6;
    grid.style.gap = gapPx + 'px';
    for (let i = 0; i < B.N; i++) {
      const el = document.createElement('div');
      el.className = 'cell'; el.dataset.i = i; el.setAttribute('role', 'button');
      el.innerHTML = '<svg class="oc" viewBox="0 0 100 100"></svg><span class="slots"></span>';
      el._oc = el.firstChild; el._slots = el.children[1]; el._key = '';
      grid.appendChild(el); cells.push(el);
    }
    marks = document.createElement('div'); marks.className = 'marks'; grid.appendChild(marks);
    fx = document.createElement('div'); fx.className = 'fx'; grid.appendChild(fx);
    comboEl = document.createElement('div'); comboEl.className = 'combo'; grid.appendChild(comboEl);
    mark = null;
    fit();
  }
  function paint(st, i) {
    const el = cells[i], o = st.owner[i], n = st.count[i], k = B.CRIT[i];
    el.classList.toggle('r', o === 0);
    el.classList.toggle('b', o === 1);
    el.classList.toggle('charged', n > 0 && n === k - 1);
    const key = o + ':' + n;
    if (el._key === key) return;
    el._key = key;
    el._oc.innerHTML = octoMarkup(n);
    let s = '';
    for (let x = 0; x < k - 1; x++) s += `<i class="${x < n ? 'on' : ''}"></i>`;
    s += `<svg class="${n === k - 1 ? 'hot' : ''}" viewBox="0 0 100 100"><path d="${STAR}"/></svg>`;
    el._slots.innerHTML = s;
  }
  function paintAll(st, popSeeded) {
    for (let i = 0; i < B.N; i++) { cells[i]._key = ''; paint(st, i); if (popSeeded && st.count[i]) bump(i, 'pop'); }
  }
  function bump(i, cls) {
    const el = cells[i];
    el.classList.remove('pop', 'flip', 'deny', 'ailast');
    void el.offsetWidth;
    el.classList.add(cls);
  }
  function fit() {
    if (!B) return;
    const r = stage.getBoundingClientRect(), chrome = 2 * (10 + 3) + 14;
    const w = (r.width - chrome - gapPx * (B.cols - 1)) / B.cols, h = (r.height - 18 - chrome - gapPx * (B.rows - 1)) / B.rows;
    cellPx = Math.max(40, Math.floor(Math.min(w, h, 118)));
    grid.style.setProperty('--cell', cellPx + 'px');
    drawMarks();
  }
  new ResizeObserver(fit).observe(stage);
  const center = i => ({ x: cells[i].offsetLeft + cellPx / 2, y: cells[i].offsetTop + cellPx / 2 });

  // Guide marks: ring on the cell, a tapping hand, and (when the tap bursts) arrows + ghost octopi to the neighbours.
  function showMark(i, withArrows) { mark = { i, withArrows }; drawMarks(); }
  function clearMarks() { mark = null; drawMarks(); }
  function drawMarks() {
    if (!marks) return;
    marks.innerHTML = '';
    for (const el of cells) el.classList.remove('target');
    if (!mark) return;
    const { i, withArrows } = mark, c = center(i);
    cells[i].classList.add('target');
    if (withArrows) {
      const W = grid.offsetWidth, H = grid.offsetHeight, sw = Math.max(3, cellPx * .045);
      let svg = `<svg class="arrows" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" style="font-size:${sw * 4}px">`;
      for (const j of B.NB[i]) {
        const d = center(j), ux = Math.sign(d.x - c.x), uy = Math.sign(d.y - c.y);
        const a = arrow(c.x + ux * cellPx * .36, c.y + uy * cellPx * .36, d.x - ux * cellPx * .14, d.y - uy * cellPx * .14, cellPx * .13);
        svg += `<path class="al" d="${a.line}" stroke-width="${sw}" stroke-dasharray="${sw * 1.6} ${sw * 2.4}"/><path class="ah" d="${a.head}"/>`;
        const g = document.createElement('div'), gs = cellPx * .34;
        g.className = 'ghost r';
        g.style.cssText = `width:${gs}px;height:${gs}px;left:${d.x + ux * cellPx * .06 - gs / 2 + (uy ? cellPx * .22 : 0)}px;top:${d.y + uy * cellPx * .06 - gs / 2 - (ux ? cellPx * .22 : 0)}px`;
        g.innerHTML = '<svg viewBox="0 0 100 100"><use href="#octo"/></svg>';
        marks.appendChild(g);
      }
      marks.insertAdjacentHTML('afterbegin', svg + '</svg>');
    }
    // fingertip sits a little right of the centre so the octopus stays visible
    const hw = cellPx * .62, hh = hw * 72 / 66, tx = c.x + cellPx * .12, ty = c.y + cellPx * .02;
    const rp = cellPx * .5;
    marks.insertAdjacentHTML('beforeend',
      `<div class="ripple" style="width:${rp}px;height:${rp}px;left:${tx - rp / 2}px;top:${ty - rp / 2}px"></div>` +
      `<div class="hand" style="width:${hw}px;height:${hh}px;left:${tx - hw * 22 / 66}px;top:${ty - hh * 4 / 72}px"><svg viewBox="-4 -2 66 72"><use href="#hand"/></svg></div>`);
  }
  function nudge() {
    const h = marks && marks.querySelector('.hand');
    if (!h) return;
    h.classList.remove('nudge'); void h.offsetWidth; h.classList.add('nudge');
  }
  function stamp(i, glyph, cls = 'nomark') {
    const c = center(i), el = document.createElement('div');
    el.className = cls; el.textContent = glyph;
    el.style.left = c.x + 'px'; el.style.top = c.y + 'px';
    fx.appendChild(el);
    el.animate([{ opacity: 1, scale: .6 }, { opacity: 1, scale: 1.1, offset: .3 }, { opacity: 0, scale: 1 }], { duration: 600 }).onfinish = () => el.remove();
  }
  function deny(i) { bump(i, 'deny'); stamp(i, '✕'); }
  function aiFlash(i) { bump(i, 'ailast'); }
  function flyer(i, j, p, ms) {
    const a = center(i), b = center(j), s = cellPx * .5, el = document.createElement('div');
    el.className = 'flyer ' + (p ? 'b' : 'r');
    el.style.width = el.style.height = s + 'px';
    el.innerHTML = '<svg viewBox="0 0 100 100"><use href="#octo"/></svg>';
    fx.appendChild(el);
    const dir = Math.sign(b.x - a.x), mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2 - cellPx * .32;
    const tr = (x, y, sc, rot) => `translate(${x - s / 2}px,${y - s / 2}px) scale(${sc}) rotate(${rot}deg)`;
    el.animate([{ transform: tr(a.x, a.y, .55, 0) }, { transform: tr(mx, my, 1, dir * 18) }, { transform: tr(b.x, b.y, .8, dir * 6) }],
      { duration: ms - 10, easing: 'cubic-bezier(.3,.6,.4,1)' }).onfinish = () => el.remove();
  }
  function splash(i, p) {
    const a = center(i), s = cellPx * 1.7, cls = p ? 'b' : 'r', ink = document.createElement('div');
    ink.className = 'ink ' + cls;
    ink.style.cssText = `width:${s}px;height:${s}px;left:${a.x - s / 2}px;top:${a.y - s / 2}px`;
    fx.appendChild(ink);
    ink.animate([{ transform: 'scale(.25)', opacity: .75 }, { transform: 'scale(1)', opacity: 0 }], { duration: 420, easing: 'ease-out' }).onfinish = () => ink.remove();
    if (reduced) return;
    for (let k = 0; k < 6; k++) {
      const d = document.createElement('div');
      d.className = 'drop ' + cls; fx.appendChild(d);
      const ang = (k / 6) * Math.PI * 2 + Math.random() * .6, dist = cellPx * (.45 + Math.random() * .3), x0 = a.x - 4, y0 = a.y - 4;
      d.animate([{ transform: `translate(${x0}px,${y0}px)`, opacity: 1 },
        { transform: `translate(${x0 + Math.cos(ang) * dist}px,${y0 + Math.sin(ang) * dist}px) scale(.3)`, opacity: 0 }],
        { duration: 360, easing: 'ease-out' }).onfinish = () => d.remove();
    }
  }
  function combo(text) {
    comboEl.textContent = text;
    comboEl.animate([
      { opacity: 0, transform: 'translate(-50%,-50%) scale(.6)' },
      { opacity: 1, transform: 'translate(-50%,-50%) scale(1.1)', offset: .25 },
      { opacity: 1, transform: 'translate(-50%,-50%) scale(1)', offset: .7 },
      { opacity: 0, transform: 'translate(-50%,-60%) scale(1)' },
    ], { duration: 800, easing: 'ease-out' });
  }
  function trophy() {
    const s = cellPx * 1.5, r = cellPx * 3.2;
    fx.insertAdjacentHTML('beforeend',
      `<div class="rays" style="width:${r}px;height:${r}px"></div>` +
      `<div class="trophy" style="width:${s}px;height:${s}px;margin:${-s / 2}px 0 0 ${-s / 2}px"><svg viewBox="0 0 100 100"><use href="#trophy"/></svg></div>`);
    fx.lastChild.animate([{ transform: 'scale(0) rotate(-20deg)' }, { transform: 'scale(1.15) rotate(6deg)', offset: .7 }, { transform: 'none' }],
      { duration: 500, easing: 'ease-out' });
  }
  // a big ✕ over the board centre (a wrong answer in a puzzle)
  function bigCross() {
    fx.insertAdjacentHTML('beforeend', '<div class="bigx">✕</div>');
    fx.lastChild.animate([{ transform: 'translate(-50%,-50%) scale(.3)', opacity: 0 }, { transform: 'translate(-50%,-50%) scale(1.1)', opacity: 1, offset: .6 },
      { transform: 'translate(-50%,-50%) scale(1)', opacity: 1 }], { duration: 300, easing: 'ease-out', fill: 'forwards' });
  }
  function reset(st) {
    fx.innerHTML = ''; clearMarks();
    paintAll(st, true);
    grid.animate([{ opacity: 0, transform: 'scale(.94)' }, { opacity: 1, transform: 'none' }], { duration: 260, easing: 'ease-out' });
  }
  const setTurn = p => app.classList.toggle('blue', p === 1);
  return { build, paint, paintAll, bump, showMark, clearMarks, nudge, deny, stamp, aiFlash, flyer, splash, combo, trophy, bigCross, reset, setTurn };
})();

/* Progress: one segment per step; the current one fills while the next step is coming.
   onPick(k), when given, makes the segments up to `reach` tappable. */
const Progress = (() => {
  const el = $('prog'); let segs = [], pick = null, reach = -1;
  function build(n, onPick) {
    el.innerHTML = '<i><b></b></i>'.repeat(n); segs = [...el.children]; pick = onPick || null;
    segs.forEach((s, k) => s.addEventListener('click', () => { if (pick && k <= reach) pick(k); }));
  }
  function set(k, canReach = -1) {
    reach = canReach;
    segs.forEach((s, x) => {
      s.className = (x < k ? 'done' : x === k ? 'cur' : '') + (pick && x <= reach ? ' pick' : '');
      const b = s.firstChild; b.style.transition = 'none'; b.style.width = '';
    });
  }
  function markDone(k) { segs[k].classList.add('solved'); }
  function run(k, ms) {
    const b = segs[k].firstChild;
    b.style.transition = `width ${ms}ms linear`;
    requestAnimationFrame(() => requestAnimationFrame(() => { b.style.width = '100%'; }));
  }
  return { build, set, run, markDone };
})();

/* Synth sound effects (same voices as the game). */
const Sfx = (() => {
  let actx = null;
  function ac() {
    if (!actx) { try { actx = new (window.AudioContext || window.webkitAudioContext)(); } catch (e) { return null; } }
    if (actx.state === 'suspended') actx.resume();
    return actx;
  }
  function tone(type, f0, f1, dur, vol, delay = 0) {
    const c = ac(); if (!c) return;
    const tt = c.currentTime + delay, o = c.createOscillator(), g = c.createGain();
    o.type = type;
    o.frequency.setValueAtTime(f0, tt); o.frequency.exponentialRampToValueAtTime(f1, tt + dur);
    g.gain.setValueAtTime(.0001, tt); g.gain.exponentialRampToValueAtTime(vol, tt + .008); g.gain.exponentialRampToValueAtTime(.0001, tt + dur);
    o.connect(g).connect(c.destination); o.start(tt); o.stop(tt + dur + .03);
  }
  return {
    unlock: ac,
    plop() { tone('sine', 320, 980, .09, .28); tone('sine', 900, 1500, .05, .08, .035); },
    boop(w) { const f = 300 * Math.pow(2, Math.min(w - 1, 24) / 6); tone('triangle', f, f * 1.45, .12, .2); tone('sine', f * 2, f * 2.6, .06, .07, .02); },
    flip() { tone('sine', 700, 1200, .05, .06); },
    deny() { tone('square', 190, 140, .1, .04); },
    fail() { tone('sawtooth', 300, 150, .25, .06); },
    ding() { tone('triangle', 880, 900, .12, .12); tone('triangle', 1320, 1340, .18, .1, .08); },
    win() { [523, 659, 784, 1047, 1319].forEach((f, k) => tone('triangle', f, f * 1.01, .22, .18, k * .09)); },
  };
})();

/* One placement plus its chain, animated wave by wave on the board.
   alive() false = the page moved on (stop). onWave() after each landing (live captions).
   Returns { won, waves } or null when stopped. */
async function playOnBoard(B, st, i, p, { checkWin, alive, onWave, comboText, waveMs = 220 }) {
  st.owner[i] = p; st.count[i]++;
  Sfx.plop(); BoardView.paint(st, i); BoardView.bump(i, 'pop');
  if (onWave) onWave();
  await sleep(160);
  let frontier = [i], wave = 0, won = false;
  while (wave < Engine.MAX_WAVE) {
    if (!alive()) return null;
    const w = Engine.waveStep(B, st, frontier);
    if (!w) break;
    wave++;
    for (const b of w.boom) { BoardView.paint(st, b); BoardView.splash(b, p); for (const j of B.NB[b]) BoardView.flyer(b, j, p, waveMs); }
    Sfx.boop(wave); if (wave >= 2 && comboText) BoardView.combo(comboText(wave));
    await sleep(waveMs);
    if (!alive()) return null;
    const flipped = Engine.applyHits(st, p, w.hits);
    for (const j of new Set(w.hits)) { BoardView.paint(st, j); BoardView.bump(j, flipped.has(j) ? 'flip' : 'pop'); }
    if (flipped.size) Sfx.flip();
    if (onWave) onWave();
    if (checkWin && !Engine.hasAny(st, 1 - p)) { won = true; break; }
    frontier = w.boom.concat(w.hits);
    await sleep(60);
  }
  await sleep(250);
  return alive() ? { won, waves: wave } : null;
}
