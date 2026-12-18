# Echolock

**Your Mac locks itself when you walk away. No camera, no Bluetooth, nothing to buy.**

Echolock plays a tone too high for most people to hear through your MacBook's speakers and listens to its echo with the built-in microphone, like a bat. Someone sitting at a laptop is never perfectly still, so the echo wobbles. An empty room gives a steady echo. When the echo goes still, Echolock locks your Mac.

Free and open source, from [studio nine](https://getstudionine.com). Native Swift and SwiftUI.

## How it behaves

- **It only listens when you're not using your Mac.** While you type or touch the trackpad, the microphone is off. After 20 seconds without input (you can change this), it starts listening.
- **It locks after you've been gone for 8 seconds** (or 5, 15 or 30). Touch any key during the countdown to cancel.
- **It fails safe.** If it can't hear its own tone (volume too low, music playing loudly, headphones in), it never locks. It just tells you why.
- **It pauses itself** when audio goes to headphones, AirPods or an external speaker, and while the screen is locked or asleep.
- **Private.** Audio is reduced to one number every 50 ms on your Mac. Nothing is recorded, stored or sent.

## Set up

1. Open Echolock and click **Calibrate…**. Sit as you normally do for 10 seconds, then walk away for 12 seconds until you hear the chime. Keep the volume at about half.
2. Echolock shows how clearly it can tell you from an empty room. If the difference is too small, try another tone in the ⋯ menu.

Requires macOS 13 Ventura or later and a Mac with built-in speakers and a microphone (any MacBook; iMacs should work too).

## Try it first: sonar-probe

To see whether your Mac and room work before trusting it to lock:

```sh
git clone https://github.com/Dharma-09/echolock && cd echolock
swift run sonar-probe          # or: swift run sonar-probe 19000
```

It prints the tone level, signal-to-noise and the presence score twice a second. Sit still for 10 seconds, then walk away: the score should drop clearly.

## Install

Download the `.dmg` from [Releases](../../releases). A Homebrew cask in the [studio nine tap](https://github.com/Dharma-09/studionine) follows the first release. Echolock is not notarised yet, so the first time, open it, then click **Open Anyway** in System Settings > Privacy & Security.

## Good to know

- **The microphone indicator.** macOS shows an orange dot while any app uses the microphone. With Echolock you'll see it only while you're away from the keyboard.
- **Who can hear it.** Most adults can't hear 20 kHz. Children, some young adults and pets may. Lower tones (18–19 kHz) are easier for the speaker but easier to hear.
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

## Licence

MIT. See [LICENSE](LICENSE).
