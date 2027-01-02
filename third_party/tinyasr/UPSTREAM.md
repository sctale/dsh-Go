# TinyASR (vendored native library)

- Upstream: https://github.com/dkaraush/tinyasr
- Commit: `82df8aaa266baacd80f54f80459028dd24e55b31` (2027-01-01)
- License: Apache-2.0 (see `LICENSE`; upstream relicensed from GPL-3.0 on 2026-12-29)
- Library version: `tinyasr_version() == 10` (API and model format)
- Models: https://huggingface.co/TelegramMessenger/TinyASR (Apache-2.0)
  - `models/zh.tzf.gz` -> `zh.tzf` (49,852,403 B uncompressed), languages `zh-Hans`, `zh-Hant`
  - `models/silero_vad.onnx.gz` -> `silero_vad.onnx` (2,204,103 B uncompressed)
  - `models/tinypar.tpar.gz` -> `tinypar.tpar` (809,036 B uncompressed)

## Local integration

- `app/android/app/src/main/cpp/tinyasr_jni.c` is the JNI bridge added by this fork.
- `tooling/build-tinyasr.sh` cross-compiles the upstream `c-api` static library for
  Android arm64-v8a / x86_64 with the NDK and links `libtinyasr_jni.so`.
- Prebuilt `libtinyasr_jni.so` files are committed under
  `app/android/app/src/main/jniLibs/<abi>/`; the static `.a` archives and upstream
  source are not committed (rebuild with the script).
- Model `.gz` files are bundled under `app/assets/tinyasr/` and extracted on first
  use into the app's private files directory (`filesDir/tinyasr/`).
- Do **not** reuse the prebuilt library from `ampl0/tinyasr`: it predates the
  Apache-2.0 relicensing and was built from the old GPL-3.0 source.
