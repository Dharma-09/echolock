// Shared drawing helpers for the promo videos. Everything is a pure function of
// time, so every frame renders the same way every time.
const L = {};

L.clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));
L.lerp = (a, b, t) => a + (b - a) * t;
L.ease = (t) => { t = L.clamp(t); return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; };
L.easeOut = (t) => 1 - Math.pow(1 - L.clamp(t), 3);
/** 0 before a, 1 after b, eased between. */
L.span = (t, a, b) => L.ease((t - a) / (b - a));
/** Fade in over `fi` after a, fade out over `fo` before b. */
L.window = (t, a, b, fi = 0.35, fo = 0.35) => Math.min(L.span(t, a, a + fi), 1 - L.span(t, b - fo, b));

L.rr = (ctx, x, y, w, h, r) => {
  r = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
};

L.text = (ctx, str, x, y, { size = 40, weight = 600, color = '#fff', align = 'center', alpha = 1, family = 'Inter', tracking = 0 } = {}) => {
  if (alpha <= 0) return;
  ctx.save();
  ctx.globalAlpha *= alpha;
  ctx.font = `${weight} ${size}px ${family}`;
  ctx.fillStyle = color;
  ctx.textAlign = align;
  ctx.textBaseline = 'middle';
  if (tracking) ctx.letterSpacing = `${tracking}px`;
  ctx.fillText(str, x, y);
  ctx.restore();
};

/** Background: near-black with a soft coloured glow. */
L.background = (ctx, W, H, glow, t) => {
  ctx.fillStyle = '#08080b';
  ctx.fillRect(0, 0, W, H);
  const gx = W / 2 + Math.sin(t * 0.3) * W * 0.08, gy = H * 0.45;
  const g = ctx.createRadialGradient(gx, gy, 0, gx, gy, Math.max(W, H) * 0.7);
  g.addColorStop(0, glow);
  g.addColorStop(1, 'rgba(8,8,11,0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, W, H);
};

/** A caption with a pill behind it. */
L.caption = (ctx, str, x, y, alpha, { size = 38, accent = '#0a84ff' } = {}) => {
  if (alpha <= 0) return;
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.font = `600 ${size}px Inter`;
  const w = ctx.measureText(str).width + size * 2.1, h = size * 1.9;
  const yy = y + (1 - alpha) * 14;
  L.rr(ctx, x - w / 2, yy - h / 2, w, h, h / 2);
  ctx.fillStyle = 'rgba(255,255,255,0.08)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,0.12)';
  ctx.lineWidth = 1.5;
  ctx.stroke();
  ctx.fillStyle = '#fff';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(str, x + size * 0.3, yy + 1);
  ctx.beginPath();
  ctx.arc(x - w / 2 + size * 0.7, yy, size * 0.17, 0, Math.PI * 2);
  ctx.fillStyle = accent;
  ctx.fill();
  ctx.restore();
};

/** End card: name, line, install command, link. */
L.endCard = (ctx, W, H, t, a, { name, line, cmd, url, accent }) => {
  if (a <= 0) return;
  const cy = H / 2;
  ctx.save();
  ctx.globalAlpha = a;
  L.text(ctx, name, W / 2, cy - 150, { size: 120, weight: 700 });
  L.text(ctx, line, W / 2, cy - 50, { size: 40, weight: 500, color: 'rgba(255,255,255,0.7)' });
  ctx.font = '500 34px "DejaVu Sans Mono", monospace';
  const w = ctx.measureText(cmd).width + 80;
  L.rr(ctx, W / 2 - w / 2, cy + 30, w, 84, 20);
  ctx.fillStyle = 'rgba(255,255,255,0.07)';
  ctx.fill();
  ctx.strokeStyle = accent;
  ctx.globalAlpha = a * 0.6;
  ctx.lineWidth = 2;
  ctx.stroke();
  ctx.globalAlpha = a;
  ctx.fillStyle = '#fff';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(cmd, W / 2, cy + 73);
  L.text(ctx, url, W / 2, cy + 180, { size: 30, weight: 500, color: 'rgba(255,255,255,0.6)' });
  L.text(ctx, 'Free to use  ·  More apps at getstudionine.com', W / 2, cy + 245, { size: 30, weight: 600, color: 'rgba(255,255,255,0.75)' });
  ctx.restore();
};

/** Deterministic smooth noise in about -1..1. */
L.noise = (x, seed = 0) => Math.sin(x * 1.7 + seed) * 0.5 + Math.sin(x * 3.1 + seed * 2.3) * 0.3 + Math.sin(x * 7.3 + seed * 0.7) * 0.2;

window.L = L;
