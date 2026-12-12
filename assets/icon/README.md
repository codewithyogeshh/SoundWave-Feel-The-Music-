# Launcher icon

The launcher art is drawn by `tool/generate_app_icon.py`. The release workflow
runs that script before the APK build, so every release carries the current
icon (black glass tile, gold ring and gold wave).

To refresh the icons by hand:

```sh
python3 -m pip install pillow
python3 tool/generate_app_icon.py
```

That writes `assets/icon/app_icon.png` and every
`android/app/src/main/res/mipmap-*/ic_launcher*.png`.
