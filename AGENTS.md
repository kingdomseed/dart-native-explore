# dart-native-explore

`dart3d/` is a 3D scene plugin for **DartNative** (dartnative.com), the
commercial Flutter-compatible framework from Presence Network. DartNative is
not the abandoned `package:dart_native`, and not Dart's native/FFI tools. It
runs on iOS and Android only.

## Environment

- `dn` CLI: `/Users/jasonholt/zero/bin/dn` (DartNative 1.10.0, engine
  cached in `~/zero/bin/cache`). Wraps flutter_tools, points at Zero engine.
  Update in place with `dn upgrade`.
- Xcode 27: `dn build ios --simulator` fails (`lipo -verify_arch` now takes one
  arch; flutter_tools passes two). Use `dn run -d <sim-id>` instead.
- PATH: `~/zero/bin` is appended LAST in `.zshrc`. DO NOT move it to the front
  — `zero/bin` contains its own `flutter`/`dart` binaries that would shadow the
  real Flutter at `~/repos/personal/sdk/flutter/bin`. The `dn doctor` warnings
  about flutter/dart resolving outside the SDK are advisory; ignore them.
- `flutter`/`dart` commands always mean real Flutter
  (`~/repos/personal/sdk/flutter`). Use `dn` for everything DartNative:
  `dn pub get`, `dn run`, `dn create`, `dn doctor`, `dn devices`, `dn emulators`.
- Android debug engine artifacts now ship in `~/zero/bin/cache` alongside
  profile and release.

## Licensing

- Official demos (playground, tutorials/*, plugins/*/example) run FREE with
  no account/key.
- Community license is free and lets you build and ship your own apps via
  dartpub.dev/framework → `dnk_...` key → `dn config --license-key` or
  `--dart-define=DN_LICENSE_KEY=dnk_...`.
- Lapsed subscription: shipped apps keep working; only new builds stop.

## Program state

- Parity target: **`flutter_scene` 0.25** right-handed world (`+X` right,
  `+Y` up, `+Z` toward viewer, `-Z` forward; `.fscene` format 6). Legacy
  0.23/0.24 parity is no longer required.
- Verification captures and logs are never committed to git (`docs/artifacts/`
  is gitignored).
- Pragmatic verification gate: A142 (Vulkan + GL) and one iOS simulator per PR;
  Fire and Wacom tablets are pre-release coverage only.

## Repo layout

- `dartnative/` — clone of github.com/DartNative/dartnative (docs, playground,
  plugin examples, `skills/dart-native` + `skills/dart-native-porting`,
  `tutorials/build_a_plugin`).
- `~/.agents/skills/` — DartNative's two official LLM skills (`dart-native`
  widget/API guide, `dart-native-porting` Flutter→DartNative playbook),
  symlinked to `dartnative/skills/`. They reference docs by repo-relative path
  — read those under `dartnative/docs/` (widgets.md, plugin_development.md,
  skia.md, etc.).

## Devices

- iPhone 17 Pro sim: `C24F3C6D-A3A9-4FB7-978E-36E67EF55354` (iOS 27.0,
  402×874 pt; kept shut down between runs). Check with
  `xcrun simctl list devices available` — the id changes when
  simulators are recreated.
- Simulator on Xcode 27 (found 2026-10-05):
  - Booting one drives the Mac's 1-minute load to 150–330 for about
    five minutes. Boot once per session, wait for the load to settle
    before building or timing, and shut down only when done.
  - Don't use `xcrun simctl bootstatus -b` (it hung for 18 minutes).
    Poll `xcrun simctl list devices booted` instead.
  - There is no Simulator.app. `DeviceHub.app` (inside Xcode.app)
    replaces it; quitting it shuts down every booted simulator, so
    don't open it.
  - `simctl` cannot rotate a device or inject touches. Touches go
    through the session's iOS-simulator tool (pass the device id on
    every call; in landscape its coordinates stay the portrait
    device's: UI point (x, y) is device (y, 874 − x)). Rotation needs
    the operator or a rotation method they have approved.
  - `dn run` on the simulator is a debug build.
- Physical iOS 27 devices: "Jason's iPad", "Holtnet" (wireless)
- Physical Android: Nothing A142 ("Pacman"), serial `00064149A002033`,
  Mali-G610 / GLES 3.2. `dn devices` doesn't list it; pass
  `-d 00064149A002033` to `dn run` and it works.
- Physical Android tablet: Amazon Fire KFTUWI, serial `GN434J02409203LD`,
  Android 11 (API 30), Mali-G52 MC2 / GLES 3.2 / Vulkan 1.1, 1200×1920.
  The low-end floor; shared with other projects, so check with the
  operator before assuming it is free.
- Physical Android tablet: Wacom DTHA116 ("RosePlus"), serial
  `5FL21V6001199`, Android 14 (API 34), MediaTek MT8781 / Mali-G57 MC2 /
  GLES 3.2 / Vulkan 1.1, 8 GB, 1440×2200. A weak GPU with plenty of
  memory: dart3d files it LOW by GPU name. It is a drawing tablet with
  its owner's content on it and is kept rotation-locked in landscape
  (`accelerometer_rotation=0`, `user_rotation=1`): install and run our
  app, nothing else, and don't launch with `adb shell monkey` — monkey
  switches auto-rotate on (use `am start`, as `tool/cold_start.sh` does).
- Device policy (operator, 2026-10-01; Wacom and the simulator added
  2026-10-05): dart3d work runs on the A142, the Fire tablet, the
  Wacom tablet and **one** iOS simulator. One simulator booted on the
  Mac at a time across all projects: if another is booted it is
  someone else's — leave it and ask. Physical iOS devices and the iPad
  are still not cleared, and Android emulators stay off (Mac mini
  load). Before launching and before any
  `adb` input, confirm the foreground is
  `com.jasonholtdigital.dart3d_example` or the launcher.

## Android build recipe (dart3d example)

- Java: Gradle 8.14 can't parse the host JDK 25 — `org.gradle.java.home`
  points at Homebrew JDK 21 in `example/android/gradle.properties`
  (already set; required for every Gradle invocation).
- Engine artifacts: dn resolves the custom engine from
  `https://cdn.dartnative.com` — `dn run` injects it; a bare Gradle
  assemble needs `FLUTTER_STORAGE_BASE_URL=https://cdn.dartnative.com`.
- Release is the tested path (`--release`).
- Manual `adb install` hits the license gate — always launch via `dn run`.
