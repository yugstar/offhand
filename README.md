# Earshot

A small voice-to-text app for the Mac menu bar. Hold the **right Option key**, speak, let go: the text appears at the cursor.

- Everything happens on your Mac. The app makes no network connection and never saves the sound.
- It listens only for modifier keys (Option, Shift...), not for what you type. See `listen()` in `Sources/App.swift`.
- The speech model is loaded while you speak and leaves the memory a minute later.
- English and Hindi, one at a time: choose in the menu.

Speech recognition by [TinyASR](https://github.com/dkaraush/tinyasr).

## Build

You need a Mac with Apple silicon, macOS 14 or later, Apple's Command Line Tools (`xcode-select --install`) and [Rust](https://rustup.rs).

```sh
./build.sh
./test.sh                               # optional: the Mac speaks a sentence, the app writes it down
cp -R build/Earshot.app /Applications/
open /Applications/Earshot.app
```

On the first start allow the **microphone** and **Accessibility** (for the key and for pasting). After a new build macOS asks for
Accessibility again: remove the old Earshot from that list and add the new one.

## Limits

- One language at a time. A sentence that mixes Hindi and English comes out worse.
- At most 5 minutes per recording.
- The text is pasted with Command-V, so an app that blocks pasting gets nothing. Use "Copy last text" in the menu.

## License

Apache 2.0. See `NOTICE` for the parts made by others.
