<p align="center">
  <b>English</b> · <a href="README.zh.md">简体中文</a>
</p>

# DSH Go（sctale 社区分支）

A community fork of [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) based on upstream **v2.3.3** (`da15c4d81`), with selected fixes from upstream **v2.4.0** (`8d197d8a9`, mobile local-engine restart fixes), distributed as an **Android arm64** build. The app is a Flutter client with the patched DeepSeek Harness runtime bundled on-device (PRoot Ubuntu, runtime `0.3.0-rc.2`).

This fork keeps the experience focused and tuned for daily use on a Samsung Galaxy S25 (One UI 9). It is licensed under AGPL-3.0. The DSH Go name, logo and mascot assets belong to the original author and are not covered by the AGPL license; see [ASSETS.md](ASSETS.md).

## Download

- **GitHub Releases:** [sctale/dsh-Go releases](https://github.com/sctale/dsh-Go/releases/latest) — APK name `dsh-go-v<version>-arm64.apk`.
- **SCTale Workshop:** [https://pocket-workshop-oepevwxacy6.qoder.zone](https://pocket-workshop-oepevwxacy6.qoder.zone) (handy if GitHub is slow; mirrors included).
- **Android 8+ / arm64-v8a only.** Packages are signed with the local Android Debug certificate (same certificate since 2.4.0, so they install over each other). If you previously installed the official DSH Go (different signature), uninstall it first — that erases chats, local runtime and settings.

## What this fork changes

- **Only the built-in DSH engine:** external agent backends (Claude Code, Codex, Pi, etc.) are hidden and disabled; upstream in-app self-update and forum/community entries are removed from the UI. Updates are manual via the release page.
- **Cleaner, lighter UI:** no launch splash, star prompts, Whale Island card or flashy extras; first-run **Simple mode** can hide Companion Room, Tavern and Pets (data is kept if re-enabled).
- **Voice:** read-aloud defaults to built-in Edge TTS (Xiaoxiao) with six Chinese voices and five rates; **Read new replies aloud** switch; `/find` search inside a chat; voice calls fixed for echo/self-interruption and route audio to the communication channel during calls; Qoder-style voice input with an always-present mic button, live captions, **Polish recognized speech** and **Hotwords**; the fork embeds **TinyASR** (Apache-2.0) with bundled Chinese models for offline dictation without the engine or system recognizer (Automatic prefers it when no DeepSeek cloud account/API key is set, or choose **TinyASR** in voice settings).
- **Samsung / One UI 9:** automatic refresh rate holds the top mode while the app is in the foreground to avoid drop/re-request hitches when scrolling (this uses more battery; choose **System** under Settings › Performance › Refresh rate for battery saving).
- **Phone control:** app rules can add apps by searching app names and package names.
- **Fork defaults are built in:** this branch defaults to fork behavior (`DSH_FORK=true`, no in-app update, DSH-only agents). Upstream behavior can be built explicitly with `--dart-define=DSH_FORK=false`.

See the [user guide](docs/guide/README.md) for every screen and setting, and [docs/architecture.md](docs/architecture.md) for the code map.

## What still talks to upstream services

The fork removes forum/community and in-app update calls, but a few optional features still use the original author's public services:

- **Plugin marketplace and download stats** use `go.chimneys.ai` / `dl.chimneys.ai` (market index and stats).
- **Hosted share links** (sharing configuration) upload encrypted payloads to `go.chimneys.ai`; the decryption key stays in the link fragment. Exporting/sharing as a file or QR code works locally without uploading.
- **Companion social invite codes** (Porch) use `go.chimneys.ai/f`.
- **Plugin page links** point to `go.chimneys.ai/p/<name>`.

If you configure no plugins, hosted links or Porch invites, the app talks only to the model/API endpoints and engine hosts you configure. Stats are off by default.

## Permissions

The manifest is shared with upstream; permissions are only used when the matching feature is enabled:

- Microphone: voice input, voice calls and live captions. Camera: QR pairing and scanning. Notifications: run notices and live activity.
- Storage / all-files access: optional **Access phone files** mode mounts storage at `/sdcard` for the local engine.
- Location, calendar, alarms: optional phone-control actions and background protection. Accessibility / Shizuku / ADB: optional phone control. Display over other apps: floating pet. Battery optimization exemption: keep the local engine running.
- `WRITE_SECURE_SETTINGS` is used through the optional privileged channels; `REQUEST_INSTALL_PACKAGES` is declared for the shared upstream manifest only — fork builds have in-app updates turned off.

## Build from source

Prerequisites: Flutter 3.47.7, Android SDK/NDK, and (on a fresh clone) the patched runtime bundle `runtime/out/arm64-v8a` (not committed, ~193 MB). Build or restore it first:

```bash
git clone https://github.com/sctale/dsh-Go.git && cd dsh-Go
bash tooling/setup-toolchain.sh && source tooling/env.sh
bash runtime/build-runtime.sh arm64-v8a          # needs Linux x86_64 + network
python -I tooling/check_runtime_bundle.py arm64  # verify runtime/out against its manifest
bash tooling/check-fork.sh                      # local fork gate (analyze, tests, generators)
bash tooling/build-apk.sh -f arm64              # passes DSH_FORK=true + DSH_SELF_UPDATE=false
```

The release build used in this fork is `flutter build apk --release --flavor arm64 --target-platform android-arm64 --build-name <version> --build-number <N> --dart-define=DSH_APP_VERSION=<version>+<N> --dart-define=DSH_FORK=true --dart-define=DSH_SELF_UPDATE=false --no-pub`. Keep a backup of `runtime/out` with its manifest; a rebuild requires Linux.

## Repository layout

- `app/` — Flutter UI, Dart client glue, Android/iOS/HarmonyOS shells.
- `packages/` — `dsh_client`, `dsh_remote`, `dsh_tavern` and vendored `dartssh2`.
- `runtime/` — PRoot/Node runtime, bridge, patches and `runtime/out` build output (ignored).
- `tooling/` — build, verification and release scripts.
- `docs/` — [user guide](docs/guide/README.md), [architecture](docs/architecture.md), design docs.

## Issues and upstream

- Fork issues: [sctale/dsh-Go issues](https://github.com/sctale/dsh-Go/issues). External pull requests are not accepted.
- Upstream project: [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) (v2.3.3 baseline; upstream v2.4.0 evaluated and only `8d197d8a9` ported). Upstream releases are evaluated case by case and only needed fixes are cherry-picked; see [AGENTS.md](AGENTS.md).

## License and credits

- Code: [AGPL-3.0](LICENSE), except `sdk/` and `examples/` which are MIT; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- Brand and assets: DSH Go name, logo, mascots and bundled companion assets follow [ASSETS.md](ASSETS.md).
- Credits: [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness), [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go), [ccch1mneyyy/dsh-TUI](https://github.com/ccch1mneyyy/dsh-TUI), [ds-harness-remote](https://github.com/liguobao/ds-harness-remote).
