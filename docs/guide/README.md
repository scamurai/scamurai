# Scamurai large-print guide

- [Hebrew](he.html)
- [Arabic](ar.html)

In your local checkout, open either HTML file in a browser to read it, print it on A4, or save it as a PDF. The text is at least 20 points. The guide displays screenshots as soon as the corresponding files exist.

## Capture the screenshots

Use Python 3 and Android SDK Platform-Tools (`adb` on `PATH`). Install a normal Scamurai debug build on a fresh Android 14 or later emulator with SMS support. Use a separate fresh emulator or restore a clean snapshot for each language. Start with an empty SMS inbox and with Scamurai still waiting to become the default SMS app. The script grants that role on the test emulator and inserts one synthetic incoming text. It leaves the reply as a draft.

Run these commands from the repository root. Use the emulator serials reported by `adb devices -l`.

```sh
python3 docs/guide/capture_screenshots.py he --serial emulator-5554
python3 docs/guide/capture_screenshots.py ar --serial emulator-5556
```

Each run writes four files under `docs/guide/screenshots/<language>/`.

| File | Screen |
| --- | --- |
| `01-setup.png` | Welcome and start button |
| `02-inbox.png` | Inbox containing the example SMS |
| `03-reading.png` | Open conversation |
| `04-replying.png` | Draft reply and Send button |

After the Floating design lands, build from the approved design revision and rerun both commands. Use `--output /tmp/scamurai-guide-test` to validate the script without adding screenshots to the guide.
