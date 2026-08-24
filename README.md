# Pocket LLM

An Android assistant that runs a language model entirely on your phone. Nothing you type is sent to a server. The default model is Qwen3 0.6B via Google's LiteRT-LM runtime, with GPU acceleration when the device supports it.

## What it does

- **On-device chat** — streaming replies, markdown, and (for Qwen3) a collapsible thinking block
- **Saved conversations** — local SQLite history, grouped by day in the drawer
- **Voice** — push-to-talk dictation and optional spoken replies, using Android's built-in speech engines
- **Model manager** — download, switch, and delete LiteRT-LM bundles, with a progress notification while a file is transferring
- **Settings** — context size, temperature, max tokens, GPU/CPU backend, thinking mode, theme, and a Hugging Face token for gated models

First launch downloads Qwen3 0.6B (344 MB). After that the app works with no network.

## Models

| Model | Size | Notes |
| --- | --- | --- |
| Qwen3 0.6B | 344 MB | Default. Multilingual, reasoning, tool calling |
| Qwen3 0.6B (Balanced) | 498 MB | Same model, more precision in sensitive layers |
| Qwen3 0.6B (Quality) | 614 MB | Highest fidelity; 8 GB RAM recommended |
| Gemma 3 1B | 584 MB | Gated — needs a Hugging Face token |
| Gemma 3 270M | 304 MB | Gated. Fast, for short replies |

Gemma bundles are hosted on gated Hugging Face repos. Add a token in Settings and accept the licence on the model page before downloading them.

## Requirements

- Android 8.0 (API 26) or newer
- **arm64-v8a only** — LiteRT-LM does not ship an x86_64 engine, so it will not run on a typical desktop emulator
- A physical phone (or an arm64 AVD) to actually generate tokens
- Enough free storage for the model you pick, plus a little extra for the download

## Run it

```bash
flutter pub get
flutter run --release
```

A debug build works for UI work. Use `--release` on a phone when you want to time generation — debug is much slower.

To produce an arm64 APK:

```bash
flutter build apk --release --target-platform android-arm64
```

The APK is around 134 MB because it includes the LiteRT-LM native libraries. The model itself is **not** bundled; it downloads on first launch.

## How it's put together

```
lib/
  data/        catalog, settings, SQLite schema and chat repository
  services/    LLM lifecycle, model install, voice (behind an interface)
  providers/   Riverpod: model phase, active chat, settings
  ui/          theme, shared widgets, Chat / Models / Settings / setup
```

Inference goes through `flutter_gemma` + `flutter_gemma_litertlm`. The engine tries GPU first and falls back to CPU. Voice is `speech_to_text` + `flutter_tts` so it can be swapped for a fully offline stack later without touching the UI.

## Tests

```bash
flutter test
```

These cover the chat controller (against a fake engine), the SQLite repository, the model catalog, and sentence chunking for spoken replies. They do **not** load a real model; that still needs a phone.
