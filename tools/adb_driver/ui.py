"""Tiny adb + uiautomator driver for ATG emulator runs (QA and rehearsals). See README.md.

Environment: ATG_DEV (adb serial, default emulator-5560), ATG_WORK (scratch folder for
screens and dumps, default <system temp>/atg_adb).
"""
import os, re, subprocess, sys, tempfile, time
import xml.etree.ElementTree as ET

DEV = os.environ.get("ATG_DEV", "emulator-5560")
ADB = "adb"
HERE = os.path.dirname(os.path.abspath(__file__))
SCR = os.environ.get("ATG_WORK") or os.path.join(tempfile.gettempdir(), "atg_adb")
os.makedirs(SCR, exist_ok=True)


def adb(*a, out=True, timeout=60):
    r = subprocess.run([ADB, "-s", DEV, *a], capture_output=True, timeout=timeout)
    return r.stdout.decode("utf-8", "replace") if out else None


def sh(cmd, timeout=60):
    return adb("shell", cmd, timeout=timeout)


class DeviceGone(Exception):
    pass


def alive():
    r = subprocess.run([ADB, "devices"], capture_output=True).stdout.decode()
    return any(l.startswith(DEV) and l.split()[1] == "device" for l in r.splitlines() if l.strip())


def ensure(restarts=None):
    """Make sure the emulator is up; restart it (cold boot) when it has vanished."""
    if alive():
        return False
    print("!! emulator gone, restarting")
    subprocess.run(["powershell", "-NoProfile", "-File", os.path.join(HERE, "start_emu.ps1")], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(60):
        time.sleep(5)
        if alive() and sh("getprop sys.boot_completed").strip() == "1":
            time.sleep(8)
            return True
    raise DeviceGone("emulator did not come back")


def dump():
    if not alive():
        raise DeviceGone("device not found")
    for _ in range(3):
        xml = os.path.join(SCR, "ui.xml")
        if os.path.exists(xml):
            os.remove(xml)
        sh("uiautomator dump /sdcard/ui.xml")
        adb("pull", "/sdcard/ui.xml", xml, out=False)
        try:
            tree = ET.parse(os.path.join(SCR, "ui.xml"))
            break
        except Exception:
            time.sleep(1)
    else:
        return []
    nodes = []
    for n in tree.iter("node"):
        t = n.get("text") or ""
        d = n.get("content-desc") or ""
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds") or "")
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        nodes.append(dict(text=t, desc=d, box=(x1, y1, x2, y2), click=n.get("clickable") == "true", cls=n.get("class")))
    return nodes


def labels(nodes=None):
    nodes = nodes if nodes is not None else dump()
    out = []
    for n in nodes:
        s = (n["text"] or n["desc"]).replace("\n", " | ")
        if s:
            out.append((s, n["box"]))
    return out


def show(nodes=None):
    for s, b in labels(nodes):
        print(f"{s[:90]!r:95} {b}")


def find(sub, nodes=None, exact=False):
    nodes = nodes if nodes is not None else dump()
    res = []
    for n in nodes:
        s = (n["text"] or n["desc"]).replace("\n", " | ")
        if not s:
            continue
        if (s == sub) if exact else (sub.lower() in s.lower()):
            res.append(n)
    return res


def center(n):
    x1, y1, x2, y2 = n["box"]
    return (x1 + x2) // 2, (y1 + y2) // 2


def tap_xy(x, y):
    sh(f"input tap {x} {y}")


def tap(sub, exact=False, idx=0, wait=1.2):
    nodes = dump()
    r = find(sub, nodes, exact)
    if not r:
        print(f"!! not found: {sub!r}")
        return False
    x, y = center(r[idx])
    tap_xy(x, y)
    time.sleep(wait)
    return True


def has(sub, nodes=None):
    return bool(find(sub, nodes))


def wait_for(sub, timeout=30, every=1.5):
    t0 = time.time()
    while time.time() - t0 < timeout:
        if has(sub):
            return True
        time.sleep(every)
    return False


def swipe(x1, y1, x2, y2, ms=400):
    sh(f"input swipe {x1} {y1} {x2} {y2} {ms}")


def back():
    sh("input keyevent 4")
    time.sleep(0.8)


def shot(name):
    path = os.path.join(SCR, name + ".png")
    with open(path, "wb") as f:
        f.write(subprocess.run([ADB, "-s", DEV, "exec-out", "screencap", "-p"], capture_output=True).stdout)
    return path


def size():
    s = sh("wm size").strip().split(":")[-1].strip()
    w, h = s.split("x")
    return int(w), int(h)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "show"
    if cmd == "show":
        show()
    elif cmd == "tap":
        tap(sys.argv[2])
    elif cmd == "shot":
        print(shot(sys.argv[2]))


def scroll_to(sub, tries=6, down=True):
    """Swipe until a label containing sub is on screen; returns the node or None."""
    for _ in range(tries):
        r = find(sub)
        if r:
            return r[0]
        if down:
            swipe(540, 1900, 540, 1000, 350)
        else:
            swipe(540, 1000, 540, 1900, 350)
        time.sleep(0.6)
    r = find(sub)
    return r[0] if r else None


def tap_scroll(sub, wait=1.2, exact=False):
    n = scroll_to(sub)
    if not n:
        print(f"!! not found after scrolling: {sub!r}")
        return False
    x, y = center(n)
    tap_xy(x, y)
    time.sleep(wait)
    return True
