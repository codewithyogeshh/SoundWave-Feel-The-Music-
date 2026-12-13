# Maintenance mode

The app reads `maintenance.json` from the `config` branch of this repository.
You can start or stop maintenance without building a new APK.

File URL:
`https://raw.githubusercontent.com/codewithyogeshh/SoundWave-Feel-The-Music-/config/maintenance.json`

## Why a separate branch

The release workflow (`.github/workflows/build-apk.yml`) builds an APK only for
pushes to `main` that touch `lib/`, `assets/`, `android/`, `web/` or
`pubspec.yaml`. The config file lives on the `config` branch, so a push there
does not start a build and does not make a new release. Keep `main` for app
code only.

## Turn maintenance on

1. Open this repository on GitHub.
2. Switch the branch from `main` to `config`.
3. Open `maintenance.json`.
4. Set `"enabled": true`.
5. Change `"title"` and `"message"` if you want different words.
6. Commit the change to the `config` branch.

The app checks the file at startup, when it comes back to the front, and then
every 5 minutes. While maintenance is on, it checks again every 45 seconds, so
the app returns to normal soon after you set `"enabled": false`.

## Fields

- `enabled` — `true` shows maintenance mode.
- `title` — heading on the maintenance screen.
- `message` — body text on the screen.
- `allowOfflinePlayback` — `true` lets users play downloaded and local songs.
  Online search and streaming stay paused. `false` keeps everyone on the
  maintenance screen.
- `endsAt` — optional ISO time, for example `"2026-12-13T18:00:00Z"`. The
  screen shows the time, and maintenance stops by itself after it.

## If the phone is offline

The last answer is saved on the phone for 2 hours. A failed check never blocks
the app after that time, so an internet outage cannot lock users out.

## Other config location

Build with
`--dart-define=SOUNDWAVE_MAINTENANCE_URL=https://example.com/maintenance.json`
to read the switch from somewhere else.
