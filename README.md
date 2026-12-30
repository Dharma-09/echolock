<h1 align="center">Echolock</h1>

<p align="center"><b>Your Mac locks itself when you walk away. No camera, no Bluetooth, nothing to buy.</b></p>

<p align="center">
  <a href="https://github.com/getstudionine/echolock/releases/latest"><img src="https://img.shields.io/github/v/release/getstudionine/echolock?label=download&color=0a84ff" alt="Latest release"></a>
  <a href="https://github.com/getstudionine/echolock/actions/workflows/build.yml"><img src="https://github.com/getstudionine/echolock/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-1d1d1f" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon-M1%20or%20later-1d1d1f" alt="Apple silicon, M1 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MIT-30d158" alt="MIT licence"></a>
  <a href="https://github.com/getstudionine/echolock/stargazers"><img src="https://img.shields.io/github/stars/getstudionine/echolock?style=flat&color=ff9f0a" alt="Stars"></a>
</p>

<p align="center">
  <img src="docs/how-it-works.svg" width="720" alt="Left: a person at a laptop makes the echo of the tone wobble, so the Mac stays unlocked. Right: an empty room gives a steady echo, so the Mac locks.">
</p>

<p align="center">
  <a href="https://github.com/getstudionine/echolock/raw/main/docs/echolock-demo.mp4"><b>▶ Watch the 30-second demo</b></a>
  · <a href="https://github.com/getstudionine/echolock/raw/main/docs/echolock-ui.mp4">the real app (MP4)</a>
  · <a href="https://github.com/getstudionine/echolock/raw/main/docs/echolock-demo-vertical.mp4">vertical version</a>
</p>

Echolock plays a tone too high for most people to hear through your MacBook's speakers and listens to its echo with the built-in microphone, like a bat. Someone sitting at a laptop is never perfectly still, so the echo wobbles. An empty room gives a steady echo. When the echo goes still, Echolock locks your Mac.

**Free to use** and open source, from [studio nine](https://getstudionine.com/?ref=echolock). Native Swift and SwiftUI.

> **Like Echolock? Get studio nine.** Nine more small Mac apps that each do one thing well: a home for the MacBook notch, window snapping, a quieter menu bar, screen capture and more. Free for 7 days, then US$9.99 once for all of them until 7 January 2027 (US$19.99 after that).
> **[getstudionine.com →](https://getstudionine.com/?ref=echolock)**

## Install

**Homebrew** (recommended):

```sh
brew tap getstudionine/studionine https://github.com/getstudionine/studionine
brew install --cask echolock
```

**Or download** the `.dmg` from the [latest release](https://github.com/getstudionine/echolock/releases/latest), open it and drag Echolock to Applications.

**First launch.** Echolock isn't notarised by Apple yet, so macOS may block it the first time. Open it once, then go to **System Settings > Privacy & Security** and click **Open Anyway**. Or run:

```sh
xattr -dr com.apple.quarantine "/Applications/Echolock.app"
```

**Permission and setup.** Open Echolock and click **Calibrate…**. macOS asks for Microphone access; sound is analysed on your Mac and never recorded or sent.

**Update** with `brew upgrade --cask echolock`. **Remove** with `brew uninstall --cask --zap echolock`.

Requires macOS 13 Ventura or later. Apple silicon only (M1 or later).

## How it behaves

- **It only listens when you're not using your Mac.** While you type or touch the trackpad, the microphone is off. After 20 seconds without input (you can change this), it starts listening.
- **It locks after you've been gone for 8 seconds** (or 5, 15 or 30). Touch any key during the countdown to cancel.
- **It fails safe.** If it can't hear its own tone (volume too low, music playing loudly, headphones in), it never locks. It just tells you why.
- **It pauses itself** when audio goes to headphones, AirPods or an external speaker, and while the screen is locked or asleep.
- **Trusted places.** On Wi-Fi networks you trust it doesn't lock; everywhere else it can lock sooner. macOS needs Location permission to give Echolock the network's name.
- **Leaves films and calls alone**, if you switch that on: no locking while something keeps the display awake.
- **Private.** Audio is reduced to one number every 50 ms on your Mac. Nothing is recorded, stored or sent.

## Set up

1. Open Echolock and click **Calibrate…**. Sit as you normally do for 10 seconds, then walk away for 12 seconds until you hear the chime. Keep the volume at about half.
2. Echolock shows how clearly it can tell you from an empty room. If the difference is too small, try another tone in the ⋯ menu.

Requires macOS 13 Ventura or later and a Mac with built-in speakers and a microphone (any MacBook; iMacs should work too).

## Try it first: sonar-probe

To see whether your Mac and room work before trusting it to lock:

```sh
git clone https://github.com/getstudionine/echolock && cd echolock
swift run sonar-probe          # or: swift run sonar-probe 19000
```

It prints the tone level, signal-to-noise and the presence score twice a second. Sit still for 10 seconds, then walk away: the score should drop clearly.

### Can echo tell that someone leans in?

`swift run sonar-probe lean-in` (about 75 seconds, with a second person) measures whether the echo tells one person from
two at your desk. A lean-in warning will be made only if it does.

## Good to know

- **The microphone indicator.** macOS shows an orange dot while any app uses the microphone. With Echolock you'll see it only while you're away from the keyboard.
- **Who can hear it.** Most adults can't hear 20 kHz. Children, some young adults and pets may. Lower tones (18–19 kHz) are easier for the speaker but easier to hear.
- **Light on battery.** The microphone and tone run only while you're away from the keyboard. While you're using your Mac, Echolock wakes once, at the moment you could have been idle long enough. When it's off, paused or the screen is locked, it doesn't wake at all.
- **Not a security guarantee.** It decides in seconds, not instantly, and a moving fan or a pet near the laptop can look like a person, which keeps it unlocked. Use it as a convenience on top of your password, not instead of one.

## How it works

The idea comes from research at Northwestern University and the University of Michigan (Tarzia, Dinda, Dick and Memik, *Sonar-based measurement of user presence and attention*, UbiComp 2009). They showed a laptop's own speaker and microphone can tell whether someone is in front of it.

- `Sources/SonarDSP` is plain Swift with unit tests that run anywhere: a Goertzel filter that measures the tone in each 50 ms block, a presence score (the average block-to-block change of the echo relative to its strength), calibration, and the rules for when to lock.
- `Sources/EcholockAudio` plays the tone (with 100 ms fades so the speaker never clicks) and reads the built-in microphone with AVAudioEngine.
- `Sources/Echolock` is the menu bar app. `Sources/sonar-probe` is the command-line probe.

```sh
swift test                  # DSP and decision tests (macOS or Linux)
./scripts/build-app.sh      # builds dist/Echolock.app and a .dmg (macOS)
```

## Screenshots

<p align="center">
  <img src="docs/echolock-ui.gif" width="360" alt="Echolock's menu: you're here, then a countdown when you walk away, then locked">
</p>

<p align="center">
  <img src="docs/echolock-light.png" width="360" alt="Echolock menu, light mode"> <img src="docs/echolock-dark.png" width="360" alt="Echolock menu, dark mode">
</p>

On macOS 26 Tahoe, Echolock uses Liquid Glass; on earlier macOS it keeps the classic look. [Download the demo video](https://github.com/getstudionine/echolock/raw/main/docs/echolock-ui.mp4) (MP4).

These are recorded from the real app on a macOS 26 build machine: `Echolock --showcase out.png [--dark]` saves a screenshot and `Echolock --demo out.mp4` records the demo.

## Contributing

Issues and pull requests are welcome. Run `swift test` before you open one; the core tests run on macOS and Linux.

## Star history

<a href="https://star-history.com/#getstudionine/echolock&Date">
  <img src="https://api.star-history.com/svg?repos=getstudionine/echolock&type=Date" alt="Star history chart" width="600">
</a>

If Echolock is useful to you, a star helps other people find it.

## Licence

MIT. See [LICENSE](LICENSE).
