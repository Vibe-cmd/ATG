# adb driver

A small Python driver for running the app on an Android emulator or phone without touching the screen by hand: it dumps the UI with `uiautomator`, finds a label, taps it, waits for text. Used for the Phase 7a release run and the Phase 8 rehearsals. It is a test aid only, never shipped, and has no dependencies beyond Python 3 and `adb`.

| File | What it does |
|---|---|
| `ui.py` | `dump`, `find`, `tap`, `tap_scroll`, `wait_for`, `swipe`, `shot` (screenshot), and `ensure()`, a watchdog that restarts the emulator if the process has vanished (it did four times in 7a, TC-P7-008) |
| `flow.py` | Flows on top of it: `go_home`, `open_director`, `prepare(scene)`, `hold_sos`. These drive the in-app Demo Director, which Phase 8 removes; re-point them at the demo console in 8.final |
| `start_emu.ps1` | Starts the emulator detached and headless (`-no-window -gpu host`) |

## Use
```bash
export PYTHONIOENCODING=utf-8
export ATG_DEV=emulator-5560              # adb serial; default emulator-5560
python -u ui.py show                      # list what is on screen, with boxes
python -u ui.py tap "Hold for 1.5"        # tap by (partial) label
python -u ui.py shot name                 # saves name.png in the work folder
```
Work files (dumps, screenshots, logs) go to `$ATG_WORK`, default `<temp>/atg_adb`.

## Notes
- Labels come from Flutter's accessibility tree, so they are the same words a screen reader hears. A tile that merges its children shows as one label.
- A long press for SOS is `input swipe x y x y 2200` (a swipe with no movement); `uiautomator` taps are too short.
- Run Python as `python -u` and set `PYTHONIOENCODING=utf-8`, or the output buffers and the rupee sign breaks on Windows.
- Start the emulator from PowerShell (`Start-Process`), not from a Bash background job, or it dies with the shell.
