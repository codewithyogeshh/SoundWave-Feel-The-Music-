# Release process

This file explains how a SoundWave release is built, where the version comes
from, and what to check when a release looks wrong.

## Workflows

| File | What it does |
| --- | --- |
| `.github/workflows/ci.yml` | Runs `flutter analyze` and the tests. Every release waits for this job. |
| `.github/workflows/build-apk.yml` | Works out the version, builds the signed APK, publishes a GitHub release, then keeps `pubspec.yaml` on that version. |
| `.github/workflows/icons.yml` | Draws the launcher icons with `tool/generate_app_icon.py` and commits the PNGs to `android/app/src/main/res` and `assets/icon`. |

## What starts a release

`build-apk.yml` runs on:

- a push to `main` that changes `lib/`, `assets/`, `android/`, `web/` or
  `pubspec.yaml`;
- a push of a `v*` tag;
- a manual run from the Actions tab (`workflow_dispatch`).

Pushes made by a workflow with the built-in `GITHUB_TOKEN` do **not** start a
release. That is why the version sync step and the icon commit never build
twice.

## How the version is chosen

The version is the higher of:

1. the version in `pubspec.yaml` (so a deliberate `1.8.0` is respected), and
2. one patch above the newest published release (so a plain code push bumps).

The tag and `versionName` come from that value. `versionCode` is
`major * 10000 + minor * 100 + patch`, so it always grows.

`tool/verify_release_version.sh` stops the build when the value passed to
`--build-name` and `--dart-define=SOUNDWAVE_VERSION` does not match the
pubspec, except for a normal automatic patch bump. A wrong version makes the
update popup compare the wrong numbers, so this check must not be weakened.

## App version shown in the app

`UpdateService.resolveInstalledVersion()` reads, in order:

1. `--dart-define=SOUNDWAVE_VERSION` (our own releases),
2. the APK's real `versionName` through `package_info_plus` (store installs
   such as Orion Store),
3. a debug fallback.

The profile screen and the update check both use that value.

## Keeping `pubspec.yaml` in step

The last step of `build-apk.yml` pulls the newest `main`, writes the released
version into `pubspec.yaml` and pushes with `GITHUB_TOKEN`. It retries five
times, because another workflow can commit while the APK builds. This step is
the only place that writes the version; do not edit it by hand.

Do not edit `pubspec.yaml` only to change the version. A version-only push
starts a full release. If you really need a new version without new code, use
the manual run from the Actions tab.

## Launcher icon

The art is drawn by `tool/generate_app_icon.py` (Pillow). The release build runs
it before `flutter build apk`, and `icons.yml` keeps the committed PNGs up to
date. Change the numbers in that script, not the PNG files.

## When a release looks wrong

1. Open the run. Read the failing step first; later steps may be skipped.
2. Check the "Resolve release version" log for the tag and `versionCode`.
3. Check that "Keep pubspec.yaml on the released version" is green. If the run
   is green but `pubspec.yaml` is old, the push was rejected; the step now
   retries, but a real failure turns the run red.
4. Download the APK from the release and confirm the version in the file name
   matches the tag.
