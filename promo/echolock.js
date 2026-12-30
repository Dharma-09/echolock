// Echolock promo: about 27.5 seconds.
const TEAL = '#64d2ff';
const GREEN = [48, 209, 88];
const ORANGE = [255, 159, 10];
const DURATION = 27.5;

function layout(W, H) {
  const vertical = H > W;
  const deskY = vertical ? 900 : 540;
  return {
    vertical,
    deskY,
    floorY: deskY + 190,
    lx: vertical ? 330 : W / 2 - 260,
    px: vertical ? 760 : W / 2 + 170,
    deskL: vertical ? 70 : W / 2 - 520,
    deskR: vertical ? W - 70 : W / 2 + 520,
    graphY: vertical ? deskY + 360 : deskY + 300,
    graphW: vertical ? 900 : 820,
    captionY: vertical ? H - 450 : H - 95,
  };
}

/** 1 while someone is at the desk, 0 while they're away. */
function presence(t) {
  if (t < 8.6) return 1;
  if (t < 10.0) return 1 - L.ease((t - 8.6) / 1.4);
  if (t < 17.2) return 0;
  return L.ease((t - 17.2) / 1.0);
}

/** Where the person is and how much they're standing (0 seated, 1 standing). */
function personState(t, lay, W) {
  const away = W + 220;
  let x = lay.px, stand = 0, walking = 0;
  if (t >= 8.0 && t < 8.5) stand = L.ease((t - 8.0) / 0.5);
  else if (t >= 8.5 && t < 18.0) stand = 1;
  else if (t >= 18.0 && t < 18.6) stand = 1 - L.ease((t - 18.0) / 0.6);
  if (t >= 8.4 && t < 10.4) { x = L.lerp(lay.px, away, L.ease((t - 8.4) / 2.0)); walking = 1; }
  else if (t >= 10.4 && t < 16.2) { x = away; }
  else if (t >= 16.2 && t < 18.0) { x = L.lerp(away, lay.px, L.ease((t - 16.2) / 1.8)); walking = 1; }
  return { x, stand, walking };
}

function drawPerson(ctx, lay, st, t) {
  const d = lay.deskY, f = lay.floorY;
  const x = st.x, s = st.stand;
  const phase = t * 7.5;
  const swing = st.walking ? Math.sin(phase) * 0.45 : 0;
  // Seated pose (facing left, towards the laptop) and standing pose, blended.
  const seated = {
    head: [x - 12, d - 165], shoulder: [x - 4, d - 110], hip: [x, d + 62],
    knee: [x - 115, d + 70], foot: [x - 115, f], knee2: [x - 105, d + 74], foot2: [x - 100, f],
    elbow: [x - 75, d - 40], hand: [lay.lx + 110, d - 24],
  };
  const legLen = 150, hipY = f - legLen;
  const standing = {
    head: [x, hipY - 205], shoulder: [x, hipY - 150], hip: [x, hipY],
    knee: [x + Math.sin(swing) * 75, hipY + 75], foot: [x + Math.sin(swing) * legLen, f],
    knee2: [x - Math.sin(swing) * 75, hipY + 75], foot2: [x - Math.sin(swing) * legLen, f],
    elbow: [x - Math.sin(swing) * 40, hipY - 80], hand: [x - Math.sin(swing) * 70, hipY - 20],
  };
  const P = {};
  for (const k of Object.keys(seated)) P[k] = [L.lerp(seated[k][0], standing[k][0], s), L.lerp(seated[k][1], standing[k][1], s)];

  ctx.save();
  ctx.strokeStyle = '#e5e5ea';
  ctx.fillStyle = '#e5e5ea';
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  const seg = (pts, w) => { ctx.lineWidth = w; ctx.beginPath(); ctx.moveTo(...pts[0]); for (const p of pts.slice(1)) ctx.lineTo(...p); ctx.stroke(); };
  seg([P.hip, P.knee2, P.foot2], 24);
  seg([P.hip, P.knee, P.foot], 26);
  seg([P.hip, P.shoulder], 46);
  seg([P.shoulder, P.elbow, P.hand], 20);
  ctx.beginPath();
  ctx.arc(P.head[0], P.head[1], 36, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
}

function drawChair(ctx, lay, alpha) {
  const d = lay.deskY, f = lay.floorY, x = lay.px;
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.strokeStyle = '#48484a';
  ctx.lineWidth = 12;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(x - 55, d + 88); ctx.lineTo(x + 45, d + 88);   // seat
  ctx.moveTo(x + 45, d + 88); ctx.lineTo(x + 58, d - 30);   // back
  ctx.moveTo(x - 45, d + 88); ctx.lineTo(x - 50, f);         // legs
  ctx.moveTo(x + 38, d + 88); ctx.lineTo(x + 45, f);
  ctx.stroke();
  ctx.restore();
}

function drawDesk(ctx, lay) {
  ctx.save();
  ctx.strokeStyle = '#3a3a3c';
  ctx.lineCap = 'round';
  ctx.lineWidth = 14;
  ctx.beginPath();
  ctx.moveTo(lay.deskL, lay.deskY); ctx.lineTo(lay.lx + 260, lay.deskY);
  ctx.stroke();
  ctx.lineWidth = 10;
  ctx.beginPath();
  ctx.moveTo(lay.deskL + 30, lay.deskY); ctx.lineTo(lay.deskL + 30, lay.floorY);
  ctx.moveTo(lay.lx + 230, lay.deskY); ctx.lineTo(lay.lx + 230, lay.floorY);
  ctx.stroke();
  // Floor.
  const g = ctx.createLinearGradient(lay.deskL - 100, 0, lay.deskR + 100, 0);
  g.addColorStop(0, 'rgba(255,255,255,0)');
  g.addColorStop(0.5, 'rgba(255,255,255,0.12)');
  g.addColorStop(1, 'rgba(255,255,255,0)');
  ctx.strokeStyle = g;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(lay.deskL - 100, lay.floorY + 2); ctx.lineTo(lay.deskR + 100, lay.floorY + 2);
  ctx.stroke();
  ctx.restore();
}

function drawLaptop(ctx, lay, lockedness) {
  const { lx, deskY: d } = lay;
  const hinge = [lx - 140, d - 12];
  const ang = (100 * Math.PI) / 180, len = 290;
  const top = [hinge[0] + Math.cos(ang) * len, hinge[1] - Math.sin(ang) * len];
  ctx.save();
  // Screen light falling towards the user; dims when locked.
  const glowA = 0.22 * (1 - lockedness * 0.8);
  const g = ctx.createRadialGradient(hinge[0], hinge[1] - 140, 10, hinge[0], hinge[1] - 140, 420);
  g.addColorStop(0, `rgba(100,210,255,${glowA})`);
  g.addColorStop(1, 'rgba(100,210,255,0)');
  ctx.fillStyle = g;
  ctx.beginPath();
  ctx.moveTo(hinge[0], hinge[1]);
  ctx.lineTo(top[0], top[1]);
  ctx.lineTo(hinge[0] + 420, hinge[1] - 300);
  ctx.lineTo(hinge[0] + 420, hinge[1] + 10);
  ctx.closePath();
  ctx.fill();
  ctx.lineCap = 'round';
  ctx.strokeStyle = '#d1d1d6';
  ctx.lineWidth = 16;
  ctx.beginPath();
  ctx.moveTo(...hinge); ctx.lineTo(...top);
  ctx.stroke();
  L.rr(ctx, lx - 152, d - 20, 290, 18, 8);
  ctx.fillStyle = '#d1d1d6';
  ctx.fill();
  ctx.restore();
  return { hinge, top };
}

/** Outgoing tone (blue) and its echo (green while someone is there). */
function drawWaves(ctx, lay, t, pres, W, alpha) {
  if (alpha <= 0) return;
  const src = [lay.lx + 40, lay.deskY - 70];
  const reflector = pres > 0.5 ? [lay.px - 40, lay.deskY - 70] : [Math.min(W - 60, lay.deskR + 80), lay.deskY - 70];
  const dist = reflector[0] - src[0];
  ctx.save();
  ctx.lineCap = 'round';
  for (let k = 0; k < 4; k++) {
    const r = ((t * 240 + k * dist / 4) % dist);
    const a = (1 - r / dist) * 0.9 * alpha;
    ctx.strokeStyle = `rgba(10,132,255,${a})`;
    ctx.lineWidth = 5;
    ctx.beginPath();
    ctx.arc(src[0], src[1], r + 20, -0.45, 0.45);
    ctx.stroke();
    // Echo back towards the laptop. Wobbles with the person; steady from an empty room.
    const wob = pres * (0.08 * Math.sin(t * 5 + k * 2));
    const r2 = ((t * 240 + k * dist / 4 + dist / 8) % dist);
    const c = pres > 0.5 ? GREEN : ORANGE;
    ctx.strokeStyle = `rgba(${c[0]},${c[1]},${c[2]},${(1 - r2 / dist) * 0.55 * alpha})`;
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.arc(reflector[0], reflector[1], r2 + 10, Math.PI - 0.4 + wob, Math.PI + 0.4 + wob);
    ctx.stroke();
  }
  ctx.restore();
}

function drawGraph(ctx, lay, W, t, alpha) {
  if (alpha <= 0) return;
  const w = lay.graphW, h = 150, x = W / 2 - w / 2, y = lay.graphY - h / 2;
  ctx.save();
  ctx.globalAlpha = alpha;
  L.rr(ctx, x, y, w, h, 24);
  ctx.fillStyle = 'rgba(255,255,255,0.05)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,0.1)';
  ctx.lineWidth = 1.5;
  ctx.stroke();
  const p = presence(t);
  const col = GREEN.map((g, i) => Math.round(L.lerp(ORANGE[i], g, p)));
  L.text(ctx, 'Echo', x + 30, y + 32, { size: 24, weight: 600, align: 'left', color: 'rgba(255,255,255,0.6)' });
  L.text(ctx, p > 0.5 ? 'someone’s here' : 'room is empty', x + w - 30, y + 32,
    { size: 24, weight: 600, align: 'right', color: `rgb(${col.join(',')})` });
  const N = 180, span = 4;
  ctx.beginPath();
  for (let i = 0; i <= N; i++) {
    const tau = t - span + (i / N) * span;
    const pr = presence(tau);
    const v = pr * 0.85 * L.noise(tau * 2.4, 1.3) + (1 - pr) * 0.04 * L.noise(tau * 6, 4.1);
    const px = x + 30 + (i / N) * (w - 60), py = y + 95 + v * 40;
    if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
  }
  ctx.strokeStyle = `rgb(${col.join(',')})`;
  ctx.lineWidth = 4;
  ctx.lineJoin = 'round';
  ctx.stroke();
  ctx.restore();
}

function lockIcon(ctx, x, y, s, open = 0) {
  ctx.save();
  ctx.fillStyle = '#fff';
  ctx.strokeStyle = '#fff';
  ctx.lineWidth = s * 0.13;
  ctx.beginPath();
  ctx.arc(x + open * s * 0.35, y - s * 0.2, s * 0.28, Math.PI, 0);
  ctx.lineTo(x + open * s * 0.35 + s * 0.28, y);
  ctx.moveTo(x + open * s * 0.35 - s * 0.28, y - s * 0.2);
  ctx.lineTo(x + open * s * 0.35 - s * 0.28, y - (open > 0.5 ? s * 0.2 : 0));
  ctx.stroke();
  L.rr(ctx, x - s * 0.45, y - s * 0.05, s * 0.9, s * 0.7, s * 0.14);
  ctx.fill();
  ctx.restore();
}

function statusBubble(ctx, x, y, alpha, draw) {
  if (alpha <= 0) return;
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.translate(x, y + (1 - alpha) * 10);
  L.rr(ctx, -175, -70, 350, 140, 34);
  ctx.fillStyle = 'rgba(38,38,44,0.92)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,0.12)';
  ctx.lineWidth = 1.5;
  ctx.stroke();
  draw(ctx);
  ctx.restore();
}

function featurePills(ctx, W, y, t, a0, vertical, fade) {
  const items = ['No camera', 'No Bluetooth', 'Nothing recorded'];
  ctx.save();
  ctx.font = '600 36px Inter';
  const widths = items.map((s) => ctx.measureText(s).width + 70);
  const gap = 24;
  if (vertical) {
    items.forEach((s, i) => {
      const a = L.span(t, a0 + i * 0.25, a0 + i * 0.25 + 0.4) * fade;
      L.caption(ctx, s, W / 2, y + i * 100, a, { size: 36, accent: TEAL });
    });
  } else {
    const total = widths.reduce((a, b) => a + b, 0) + gap * (items.length - 1);
    let x = W / 2 - total / 2;
    items.forEach((s, i) => {
      const a = L.span(t, a0 + i * 0.25, a0 + i * 0.25 + 0.4) * fade;
      L.caption(ctx, s, x + widths[i] / 2, y, a, { size: 36, accent: TEAL });
      x += widths[i] + gap;
    });
  }
  ctx.restore();
}

function drawEcholock(ctx, W, H, t) {
  const lay = layout(W, H);
  L.background(ctx, W, H, 'rgba(100,210,255,0.13)', t);

  const intro = L.window(t, 0.2, 3.0, 0.5, 0.5);
  L.text(ctx, 'Walk away.', W / 2, H / 2 - 50, { size: lay.vertical ? 84 : 92, weight: 700, alpha: intro });
  L.text(ctx, 'Your Mac locks itself.', W / 2, H / 2 + 55, { size: lay.vertical ? 70 : 92, weight: 700, color: TEAL, alpha: L.window(t, 0.9, 3.0, 0.5, 0.5) });

  const stage = L.window(t, 2.8, 20.1, 0.6, 0.5);
  if (stage > 0) {
    ctx.save();
    ctx.globalAlpha = stage;
    if (lay.vertical) {
      L.text(ctx, 'Echolock', W / 2, 250, { size: 84, weight: 700 });
      L.text(ctx, 'Locks your Mac when you leave', W / 2, 330, { size: 34, weight: 500, color: 'rgba(255,255,255,0.6)' });
    } else {
      L.text(ctx, 'Echolock', 80, 80, { size: 44, weight: 700, align: 'left' });
    }
    const pres = presence(t);
    const locked = L.span(t, 14.0, 14.4) * (1 - L.span(t, 19.0, 19.4));
    drawDesk(ctx, lay);
    drawChair(ctx, lay, 1);
    drawLaptop(ctx, lay, locked);
    drawWaves(ctx, lay, t, pres, W, L.window(t, 3.2, 19.4, 0.6, 0.5) * (1 - 0.7 * locked));
    drawPerson(ctx, lay, personState(t, lay, W), t);
    drawGraph(ctx, lay, W, t, L.window(t, 3.6, 19.6, 0.6, 0.5));

    // Bubbles above the laptop.
    const bx = lay.lx - 40, by = lay.deskY - (lay.vertical ? 400 : 380);
    const count = 3 - Math.floor(L.clamp((t - 11.0) / 1.0, 0, 2.99));
    statusBubble(ctx, bx, by, L.window(t, 10.8, 14.0, 0.3, 0.25), (c) => {
      L.text(c, 'Locking in', 0, -28, { size: 28, weight: 600, color: 'rgba(255,255,255,0.7)' });
      L.text(c, `${count}`, 0, 22, { size: 64, weight: 700, color: `rgb(${ORANGE.join(',')})` });
    });
    statusBubble(ctx, bx, by, L.window(t, 14.0, 17.8, 0.25, 0.3), (c) => {
      lockIcon(c, -95, 0, 70);
      L.text(c, 'Locked', -40, 4, { size: 44, weight: 700, align: 'left' });
    });
    statusBubble(ctx, bx, by, L.window(t, 18.3, 20.0, 0.25, 0.3), (c) => {
      const dots = Math.min(6, Math.max(0, Math.floor((t - 18.45) / 0.07)));
      const unlocked = t > 19.0;
      if (!unlocked) {
        for (let i = 0; i < 6; i++) {
          c.beginPath();
          c.arc(-90 + i * 36, 0, 10, 0, Math.PI * 2);
          c.fillStyle = i < dots ? '#fff' : 'rgba(255,255,255,0.2)';
          c.fill();
        }
      } else {
        lockIcon(c, -125, 0, 64, 1);
        L.text(c, 'Welcome back', -70, 4, { size: 34, weight: 700, align: 'left' });
      }
    });
    ctx.restore();

    const cy = lay.captionY;
    L.caption(ctx, 'Plays a tone too high to hear', W / 2, cy, L.window(t, 3.4, 6.1), { accent: TEAL });
    L.caption(ctx, 'While you’re there, its echo wobbles', W / 2, cy, L.window(t, 6.2, 9.6), { accent: TEAL });
    L.caption(ctx, 'You leave: the echo goes still', W / 2, cy, L.window(t, 9.7, 13.9), { accent: TEAL });
    L.caption(ctx, 'Away 8 seconds  →  locked', W / 2, cy, L.window(t, 14.0, 16.4), { accent: TEAL });
    L.caption(ctx, 'Back? Unlock as usual', W / 2, cy, L.window(t, 16.5, 20.0), { accent: TEAL });
  }

  // Features.
  const fa = L.window(t, 20.2, 23.4, 0.4, 0.4);
  if (fa > 0) {
    ctx.save();
    ctx.globalAlpha = fa;
    L.text(ctx, 'Listens only while you’re not typing.', W / 2, H / 2 - (lay.vertical ? 260 : 130), { size: lay.vertical ? 46 : 52, weight: 700 });
    L.text(ctx, 'Everything stays on your Mac.', W / 2, H / 2 - (lay.vertical ? 195 : 60), { size: lay.vertical ? 46 : 52, weight: 700, color: TEAL });
    ctx.restore();
    featurePills(ctx, W, H / 2 + (lay.vertical ? -40 : 80), t, 20.5, lay.vertical, fa);
    ctx.globalAlpha = 1;
  }

  L.endCard(ctx, W, H, t, L.span(t, 23.6, 24.3), {
    name: 'Echolock',
    line: 'Walk away and your Mac locks. No camera needed.',
    cmd: 'github.com/getstudionine/echolock',
    url: 'Download free on GitHub, or install with Homebrew',
    accent: TEAL,
  });
}

window.SCENE = { draw: drawEcholock, duration: DURATION };
