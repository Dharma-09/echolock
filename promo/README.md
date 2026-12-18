# Demo video

The demo videos in `docs/` are drawn in code. Every frame is a pure function of time, so a render is repeatable.

```sh
npm install playwright          # once; needs Chromium and ffmpeg
node render.js echolock 1920 1080 ../docs/echolock-demo.mp4            # landscape, for GitHub and X
node render.js echolock 1080 1920 ../docs/echolock-demo-vertical.mp4   # vertical, for Reels, TikTok and Shorts
node render.js echolock 1920 1080 --stills 2,5,10                # preview frames as PNGs
```

Edit the timings and text in `echolock.js`. Shared drawing helpers are in `lib.js`.
