<p align="center"><img src="docs/icon.png" width="112" alt=""></p>
<h1 align="center">Offhand</h1>
<p align="center"><b>Press a key, speak, press it again. Your words appear wherever you are typing.</b><br>
Offline voice typing for the Mac in over 70 languages, Hindi and English among them.<br>
A free, open-source alternative to Wispr Flow, built on <a href="https://github.com/dkaraush/tinyasr">TinyASR</a>.</p>
<p align="center"><img src="docs/demo.gif" width="720" alt="The key is pressed, a small pill says Listening, and the spoken sentence appears in a coding agent"></p>

- **Private.** Your voice becomes text on your Mac. Nothing is sent, and no recording is kept.
- **Small.** A 41 MB app that uses about 20 MB of memory until you speak.
- **Free.** No account, no ads, open source.

The speech to text is done by [TinyASR](https://github.com/dkaraush/tinyasr), a tiny offline model. [Check every promise yourself](#can-you-trust-it).

## Install

You need a Mac with Apple silicon (M1 or later) and macOS 14 or later.

1. Download `Offhand.zip` from [Releases](../../releases/latest), open it, and drag **Offhand** to Applications.
2. Open it. macOS says **"Offhand" Not Opened**, because the app is not registered with Apple, which costs $99 a year. Click **Done**, not Move to Trash.
3. If you [trust it](#can-you-trust-it), go to **System Settings, Privacy & Security**, scroll down to Security and click **Open Anyway**. macOS may ask again after an update. If you would rather not, [build it yourself](#build-it-yourself).
4. A window asks for two permissions, one at a time, and then shows the key to press.

<p align="center"><img src="docs/window.png" width="440" alt="The window: the key to press is lit on a drawn keyboard"></p>

| Permission | Why | Without it |
|---|---|---|
| Microphone | To hear you | It cannot work |
| Accessibility | To write the words at your cursor | They go to the clipboard and you press ⌘V |

Accessibility is a strong permission: macOS would let an app that has it do much more than write. This one only writes, in [`Typing.swift`](Sources/Typing.swift). If you do not want to rely on that, leave it off.

## Use

- **Press the Option key on the right of the space bar**, speak, **press it again**. Or hold it while you speak and let go (push to talk).
- Changed your mind? Press **Esc** while it listens: nothing is written.
- Prefer another key? Click it in the window and press another one: right Command, F5, or several together such as ⌃⌥Space. For fn, first set **Press fn key to** to **Do Nothing** in System Settings, Keyboard.
- Works in any app where you can type: your editor, a chat, the terminal, or an AI agent that you would rather talk to.
- Names and terms it gets wrong, such as kubectl or a colleague's name: add them under **My words** in the menu bar icon, one per line. Up to about 30 help it hear better.
- The menu bar icon also has your languages, the last text, "Start at login" and "Check for updates", which opens your browser.

## Update

1. In the menu bar icon, choose **Check for updates**. Your browser opens the newest version; the menu shows yours next to **Quit**.
2. Download `Offhand.zip` and open it. Quit Offhand, drag the new one to Applications and click **Replace**. Your permissions stay.

## Languages

English is in the app. Add only the ones you speak, so that the app stays small:

1. In the menu bar icon or the window, choose **Add a language** and pick one.
2. Your browser downloads one file, such as `Hindi.offhand`, about 40 MB. The app cannot download it, because it cannot go online.
3. Open that file. The language is ready and chosen.

The app takes a file only if it is, to the byte, one it knows ([`languages.tsv`](languages.tsv)). There are over 70 languages, among them Hindi, Marathi, Urdu, Bengali, Tamil, Telugu, Kannada, Malayalam, Gujarati, Punjabi, Odia, Assamese, Spanish, French, German, Portuguese, Italian, Russian, Arabic, Chinese, Japanese and Korean.

Hindi keeps English words in English letters, the way people write: *Login पेज का बग ठीक कर दो और एक test भी लिख दो*.

## Can you trust it?

You give this app your microphone, so do not take its word for anything. Here is how to check each answer.

| You may ask | The answer | Check it |
|---|---|---|
| Does my voice leave my Mac? | No. The app works without internet and has no permission to use it. | `codesign -d --entitlements - /Applications/Offhand.app` lists two entries: the sandbox and the microphone. There is no network entry. |
| When does it listen? | Only when you press your key, until you press it or Esc. macOS shows its orange microphone dot meanwhile. | [`App.swift`](Sources/App.swift), [`Recorder.swift`](Sources/Recorder.swift) |
| Does it read what I type? | No. It notices your chosen key, Esc while it listens, and that some other key was pressed, but not which one. | [`TalkKey.swift`](Sources/TalkKey.swift), under 100 lines |
| What does it save? | Your key, your words, your languages and the language files you add. Sound is dropped once it is text. The last text stays in memory until you quit. | Look in `~/Library/Containers/io.github.yugstar.offhand` |
| Can it read my files? | No. The sandbox gives it a folder of its own, and it can read a language file that you open with it. | The same `codesign` command |
| Was the download built from this code? | Yes, by GitHub, with a signed record. | `gh attestation verify Offhand.zip --repo yugstar/offhand` |
| What does it cost? | Nothing. No account, no trial, no ads, no analytics. | [Apache 2.0](LICENSE) |

[`test.sh`](test.sh) tries to go online with the app's own rights and fails the build unless macOS refuses.

<p align="center"><img src="docs/how.svg" width="720" alt="Your voice goes from the microphone to the speech model to your cursor, all on your Mac. The internet is not used."></p>

## What it needs

| | |
|---|---|
| Size | 41 MB, and about 40 MB for each language file you add |
| Memory before you speak | about 20 MB |
| Memory while writing | about 100 MB. macOS 15 gets it back a minute later; macOS 26 leaves it to the app until other apps need it |
| Time for a 4-second sentence | about 0.2 seconds |

Measured on GitHub's Apple silicon Macs with macOS 15 and 26.

## What it cannot do

- One language at a time: you choose it, the app does not guess it. Only Hindi was tried with English words mixed in.
- It writes when you finish, not while you speak.
- One recording is at most 5 minutes.
- No Intel Macs.

The speech model makes mistakes: its makers [measured](https://huggingface.co/TelegramMessenger/TinyASR) about 8 wrong words in 100 for English and 10 for Hindi on the FLEURS test.

## Build it yourself

You need Apple's Command Line Tools (`xcode-select --install`) and [Rust](https://rustup.rs).

```sh
git clone https://github.com/yugstar/offhand && cd offhand
./build.sh
./test.sh                                 # speaks a sentence, checks the text, that the network is refused, and that a language can be added
cp -R build/Offhand.app /Applications/
```

## Remove it

Quit it from the menu bar, move it from Applications to the Trash, and delete `~/Library/Containers/io.github.yugstar.offhand`. Nothing else was put on your Mac.

## Found a problem?

Open an [issue](../../issues). For a security problem use **Report a vulnerability** on the [Security](../../security) page, so that it can be fixed before it is public.

## Thanks

Speech recognition is [TinyASR](https://github.com/dkaraush/tinyasr) by Dmytro Karaush and Telegram (Apache 2.0), with [Silero VAD](https://github.com/snakers4/silero-vad) (MIT). Offhand is a separate project, not made by them. See [NOTICE](NOTICE).
