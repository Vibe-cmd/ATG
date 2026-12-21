"""Helpers for the in-app Demo Director flow. Phase 8 replaces the Director with the demo console;
re-point open_director/prepare at the console then (8.final)."""
import time, sys, json
import ui

LOG = open(ui.os.path.join(ui.SCR, "rehearsal.log"), "a", encoding="utf-8")

def log(msg):
    line = time.strftime("%H:%M:%S ") + msg
    print(line, flush=True)
    LOG.write(line + "\n"); LOG.flush()

def texts(n=None):
    return [s for s, b in ui.labels(n)]

def any_has(sub, n=None):
    return any(sub.lower() in t.lower() for t in texts(n))

def go_home():
    # leave whatever screen by tapping Back until Home's SOS is visible
    for _ in range(6):
        n = ui.dump()
        if any_has("Hold for 1.5 seconds", n):
            return True
        if ui.find("Home | Home", n, exact=True):
            ui.tap("Home | Home", exact=True, wait=1.2)
        elif ui.find("Back to home", n):
            ui.tap("Back to home", wait=1.2)
        elif ui.find("Back", n):
            ui.tap("Back", wait=1.0)
        else:
            ui.sh("input keyevent 4"); time.sleep(1)
    return any_has("Hold for 1.5 seconds")

def open_director():
    go_home()
    ui.tap("Demo Presenter", exact=True, wait=1.5)
    ui.tap("Demo menu", wait=1.5)

def prepare(scene):
    """Open the Director, Prepare scene N, return (seconds_reported_text)."""
    open_director()
    if scene == 5:
        ui.swipe(540, 1800, 540, 1000, 400); time.sleep(0.6)
    t0 = time.time()
    ok = ui.tap(f"Prepare scene {scene}", wait=0.5)
    if not ok:
        ui.swipe(540, 1800, 540, 900, 400); time.sleep(0.6)
        ok = ui.tap(f"Prepare scene {scene}", wait=0.5)
    msg = None
    for _ in range(40):
        n = ui.dump()
        for t in texts(n):
            if t.startswith(f"Scene {scene} is ready") or "refused" in t.lower() or "only an admin" in t.lower() or "could not" in t.lower():
                msg = t
        if msg: break
        time.sleep(1)
    log(f"prepare scene {scene}: {msg}")
    return msg

def hold_sos(ms=2200):
    ui.sh(f"input swipe 540 1106 540 1106 {ms}")
    time.sleep(2.5)
