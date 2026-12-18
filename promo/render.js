// node render.js <scene> <W> <H> <out.mp4|--stills t1,t2,...> [fps]
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');

(async () => {
  const [scene, W, H, out, fpsArg] = process.argv.slice(2);
  const fps = Number(fpsArg || 30);
  const dir = __dirname;
  const html = fs.readFileSync(path.join(dir, 'page.html'), 'utf8').replace('SCENE.js', `${scene}.js`);
  fs.writeFileSync(path.join(dir, `_${scene}.html`), html);
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.goto('file://' + path.join(dir, `_${scene}.html`));
  await page.evaluate(async () => { await document.fonts.load('700 40px Inter'); await document.fonts.load('500 40px Inter'); await document.fonts.load('600 40px Inter'); });
  await page.evaluate(([w, h]) => setup(w, h), [Number(W), Number(H)]);
  const duration = await page.evaluate(() => SCENE.duration);

  if (out === '--stills') {
    const times = process.argv[6].split(',').map(Number);
    for (const t of times) {
      const url = await page.evaluate(([t]) => frame(t, 'image/png'), [t]);
      fs.writeFileSync(path.join(dir, `still_${scene}_${W}x${H}_${t}.png`), Buffer.from(url.split(',')[1], 'base64'));
    }
    await browser.close();
    return;
  }

  const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'mjpeg', '-i', '-',
    '-c:v', 'libx264', '-preset', 'slow', '-crf', '19', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], { stdio: ['pipe', 'inherit', 'inherit'] });
  const total = Math.round(duration * fps);
  for (let i = 0; i < total; i++) {
    const url = await page.evaluate(([t]) => frame(t), [i / fps]);
    if (!ff.stdin.write(Buffer.from(url.split(',')[1], 'base64'))) await new Promise(r => ff.stdin.once('drain', r));
  }
  ff.stdin.end();
  await new Promise(r => ff.on('close', r));
  await browser.close();
  console.log(`wrote ${out} (${total} frames)`);
})();
