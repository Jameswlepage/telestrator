![Telestrator drawing over a web page](docs/screenshot.png)

# Telestrator

Draw on your Mac's screen, over any app. Made for demos, calls and recordings.

- Pen, arrows, boxes and numbers that count up as you click
- One shortcut to start and stop, with nothing to click first
- A small floating toolbar you can hide
- A native SwiftUI app that never goes online

## Install

You need macOS 26 and Xcode 26.

```bash
git clone https://github.com/Jameswlepage/telestrator.git
cd telestrator
scripts/build.sh --install
```

## Use

| Keys | What it does |
|---|---|
| Tap right ⇧⌥ | Start drawing. Tap again to stop and clear |
| Hold right ⇧⌥ | Draw only while held |
| Double-tap right ⌘ | Show or hide the toolbar |

⇧⌥ needs Accessibility access, which macOS asks for the first time you open the app. Until you allow it, use right ⌘⇧ instead.

Sharing or recording? Share your whole screen, not one window, or your drawings won't show.

## More

- [All the shortcuts and settings](docs/usage.md)
- [How it works, and what it can see](docs/how-it-works.md)

## License

[MIT](LICENSE)
