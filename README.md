<p align="center"><img src="Resources/AppIcon.png" width="140" alt="The Earshot icon: a bright window with sound leaving it, and a dim window behind"></p>

<h1 align="center">earshot</h1>

<p align="center"><b>sound comes from where its window is.</b><br>
Drag a video left and it plays from the left. Cover it and it plays from the next room.<br>
<sub>A Mac menu-bar app by Apurva · free and open source</sub></p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.2%2B-111111?style=for-the-badge&logo=apple" alt="macOS 14.2+">
  <img src="https://img.shields.io/badge/license-MIT-111111?style=for-the-badge" alt="MIT">
  <a href="https://github.com/apurvamukherjee/earshot/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/apurvamukherjee/earshot/ci.yml?style=for-the-badge&color=111111&label=tests" alt="Tests"></a>
</p>

---

### left and right.
<p align="center"><img src="docs/drag.svg" width="680" alt="A video window is dragged from left to right, and the sound moves from the left ear to the right"></p>

### the next room.
<p align="center"><img src="docs/room.svg" width="680" alt="A video window is covered by another window, and its sound turns soft and muffled"></p>

---

> **Status: early.** Measured working on a MacBook Air's speakers with macOS 27.3. Bluetooth headphones, a second display and older versions of macOS haven't been tried yet. There is no download; build it yourself below.

## What it does

| You | You hear |
|---|---|
| Drag a playing window to the left | It moves to your left ear, as far as you set |
| Put another window over it | It gets softer and muffled, as if through a wall |
| Bring it back to the front | It comes back, clear |
| Hide it, minimise it or leave its Space | The next room |
| Take a call | Nothing changes: apps using the microphone are never touched |

- **Several apps at once.** Each playing app is moved on its own.
- **More than one display.** Left and right run across all of them.
- **In front and in the centre, nothing changes.** The sound passes through as it was made.
- **It never clicks.** Sound glides to its new place instead of jumping.
- **Per app.** Untick an app in the menu and it always plays as it is.

The menu shows your desktop in miniature, with the playing windows lit. Settings has two sliders, *Left and right* and *Next room*, and either can be turned off.

## Measured

A steady 500 Hz tone in a test window, read back from what Earshot sent to the speakers, at the default settings:

| Window | Left ear | Right ear |
|---|---|---|
| On the left, in front | 100 % | 45 % |
| On the right, covered | 25 % | 43 % |
| In the centre, covered | 30 % | 30 % |

Higher sounds drop further when covered, which is what makes them muffled. Moving between these left no gaps, and Earshot adds at most about 23 ms of delay. In a separate prototype, the same kind of tap ran beside another app listening to the Mac's sound, started in either order.

## Good to know

- **Joining a call in a browser** while it plays takes up to a second to notice. After that all of the browser's sound is left alone until the call ends.
- **A browser is one app.** macOS gives Earshot one sound per app, so two videos in two Chrome windows come from the same place: Chrome's front window.
- **Speakers or headphones.** Left and right are easiest to hear on headphones.
- **The first moment is unmoved.** When an app starts playing, Earshot needs a moment to pick it up, so its first instant plays as usual.

## Build

Needs macOS 14.2 or later on Apple silicon, and Xcode 16 or later.

```sh
git clone https://github.com/apurvamukherjee/earshot.git
cd earshot
scripts/build-app.sh       # build/Earshot.app, ad-hoc signed
open build/Earshot.app
```

The first time something plays, macOS asks to allow **System Audio Recording**. That is the only permission Earshot uses. Without it, every app simply plays as usual. An ad-hoc signed build may be asked again after a rebuild; set `SIGN_ID` to a certificate of yours to avoid that.

```sh
swift test                       # placement and sound processing
swift scripts/make-icon.swift    # the icon
```

## Privacy

Earshot has no network code, no analytics and no account. Sound goes from the app, through Earshot, to your speakers. It is never recorded or saved. Earshot reads where windows are, not what is in them.

## How it works

- `Sources/EarshotCore` is pure Swift with no AppKit or audio devices. `Placement` turns the windows on screen into left-right and depth. `Spatializer` moves the samples.
- `Sources/Earshot/Audio` finds the apps that play and gives each a *voice*: a Core Audio process tap, joined to the speakers in a private aggregate device. The tap silences the app only while Earshot reads it, so if Earshot quits or crashes the app is heard again.
- `Sources/Earshot/Stage` follows the windows. It looks often while something moves, rarely otherwise, and not at all when no app uses sound.

## License

[MIT](LICENSE).
