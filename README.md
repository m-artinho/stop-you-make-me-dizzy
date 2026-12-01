<img src="Resources/icon.png" width="128" alt="Dizzy icon">

# Dizzy

A tiny macOS menu bar app for people who scroll and fling the mouse around too fast while sharing their screen.

When you move too fast, a **soft red glow** appears around the edges of your screen. It fades out once you slow down.
**Only you see it**: the glow is hidden from screen sharing and screen recording, so the people on the call never notice.

Made because "you're moving the screen too fast" is feedback I keep getting when presenting. It's an ADHD thing, and it's unconscious, so I wanted a nudge I can't miss.

- No network access, no tracking, no permissions to grant.
- Everything stays on your Mac.

## What counts as "too fast"

It watches, across all apps:

- **Scroll speed** (mouse wheel or trackpad)
- **Dragging**, like panning a Figma canvas
- **Very fast cursor flings**
- **Jumping up and down**: scrolling back and forth several times in about a second

Pick **Relaxed**, **Normal** or **Strict** in the menu to change how fast is too fast.

## Install

You need **macOS 13 or later** and the Command Line Tools (for the Swift compiler). No full Xcode is needed.

1. Check you have the Command Line Tools:
   ```bash
   xcode-select -p
   ```
   If that prints an error, install them:
   ```bash
   xcode-select --install
   ```
2. Get the code:
   ```bash
   git clone https://github.com/m-artinho/stop-you-make-me-dizzy.git
   ```
   ```bash
   cd stop-you-make-me-dizzy
   ```
3. Build, install to `~/Applications` and launch:
   ```bash
   ./build.sh install
   ```

A tortoise appears in your menu bar. You can also open it with **Cmd+Space** and typing **Dizzy**.

## Using it

Click the tortoise:

- **Watch my mouse**: turns it on or off. The icon dims when it's off.
- **Sensitivity**: Relaxed, Normal or Strict.
- **Preview border**: shows the glow for a moment so you can see what it looks like.

### Check it's hidden on your call app

The glow uses the macOS setting that keeps a window out of screen capture. A full-screen screenshot doesn't show it, but call apps capture the screen in different ways, so test yours once:

1. Start a call with just yourself in Zoom, Meet or Teams.
2. Share your **entire screen** and click **Preview border**.
3. Check the shared view. The glow shouldn't be there.

If it does show up, share a single **window** instead of the whole screen. The glow is its own window, so it's never part of another window's capture.

### Tune the speed limits

To see the live speeds while you scroll, quit Dizzy from the menu and run it from Terminal:

```bash
DIZZY_DEBUG=1 ~/Applications/Dizzy.app/Contents/MacOS/Dizzy
```

It prints lines like `scroll 3200  drag 0  move 450  flips 1 -> 1.07`. Anything at **1.00 or above** shows the glow.
The limits live in `Sensitivity` at the top of [`Sources/main.swift`](Sources/main.swift). Run `./build.sh install` after changing them.

## Development

- `./build.sh` builds in `~/Library/Caches/Dizzy-build` with an ad-hoc code signature. `./build.sh install` also copies it to `~/Applications` and relaunches it.
- `./scripts/make-icon.sh` redraws the app icon from [`scripts/make-icon.swift`](scripts/make-icon.swift).
- Everything is in one file: [`Sources/main.swift`](Sources/main.swift).

## Uninstall

1. Click the tortoise, then **Quit Dizzy**.
2. Remove the app, its build cache and its settings:
   ```bash
   rm -rf ~/Applications/Dizzy.app ~/Library/Caches/Dizzy-build
   ```
   ```bash
   defaults delete local.dizzy
   ```

## License

[MIT](LICENSE): free to use, modify and share, including commercially. Keep the copyright notice.
