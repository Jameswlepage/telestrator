# How it works

Telestrator is a small Swift package with no dependencies.

| File | What it does |
|---|---|
| `App.swift` | Menu bar item, startup, and connecting the parts |
| `Model.swift` | Current tool, color, size and settings |
| `Canvas.swift` | The transparent window over each display, and its mouse and keys |
| `Marks.swift` | Lines, arrows, boxes and numbers |
| `Toolbar.swift` | The floating toolbar |
| `Settings.swift` | The Settings window |
| `ChordWatcher.swift` | Spots the shortcuts |
| `OptionShield.swift` | Keeps ⌥ from other apps during ⇧⌥ |

## Drawing

Starting puts a clear window over each display. It takes the mouse and keyboard without making Telestrator the active app, so whatever you were using stays in front. Stopping removes it.

## Shortcuts

macOS shortcuts normally need a letter key. Telestrator's use only modifier keys, so `ChordWatcher` checks which modifiers are down about 30 times a second.

If you press another key or click before it starts drawing, it assumes you meant a normal shortcut and does nothing.

## Sharing ⌥ with other apps

Some apps start when you press ⌥ alone, so ⇧⌥ would set them off too. `OptionShield` receives modifier keys before other apps do:

- ⌥ with right ⇧ is hidden from other apps.
- ⌥ alone is passed on after 0.06 seconds, the time it waits to see if ⇧ follows.

This is the only part that needs Accessibility access. With right ⌘⇧ as the shortcut, it is off.

## What it can see

- **Which modifier keys are down**, at any time.
- **How many** keys and clicks have been pressed, but not which keys.
- **Keys you press while drawing**, because the canvas has the keyboard.

It doesn't record your screen, save your drawings or connect to the internet.

## Build and test

```bash
swift test
```

```bash
scripts/build.sh
```

The canvas tests cover your screen for a moment.

The build is signed with your Apple Development certificate if you have one. That lets macOS remember Accessibility access between builds.
