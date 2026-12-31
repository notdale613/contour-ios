#!/usr/bin/env python3
"""Makes the preview page from the simulator pictures: python3 scripts/preview.py <folder with png and json> <new folder>

The page shows the real pictures of the app. The buttons in them can be tapped. The pictures of a long screen are joined into one that scrolls,
with the bar at the top and the tabs at the bottom staying in place.
The pictures only hold the invented log (-demo)."""
import base64, io, json, os, sys
import numpy as np
from PIL import Image

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
have = sorted(f[:-4] for f in os.listdir(src) if f.endswith(".png") and not f.startswith(("wide-", "map-scrolled", "map-closed")))
long = [["you"] + [f"progress{i}" for i in range(1, 9)], ["settings"] + [f"settings{i}" for i in range(1, 6)], ["run"] + [f"run{i}" for i in range(1, 7)], ["home", "feed", "feed2", "feed3", "feed4"]]
long += [[n] + [f"{n}{i}" for i in range(2, 9)] for n in ("activities", "more", "events", "clubs", "challenges", "search", "notices", "weights")]
long = [[n for n in c if n in have] for c in long if c[0] in have]
long = [c for c in long if len(c) > 1]
title = {"home": "Home", "feed": "Home, further down", "menu": "Add menu", "post": "New post", "posted": "After posting", "add": "Add Activity", "search": "Search", "notices": "Notifications", "claude": "Claude Live Link", "events": "Groups, Events", "clubs": "Groups, Clubs",
         "challenges": "Groups, Challenges", "you": "You, Progress", "activities": "You, Activities", "gallery": "You, Gallery", "more": "You, More", "settings": "Settings", "devices": "Manage Devices", "weights": "Weight workout", "muscles": "Choosing muscles",
         "muscles2": "Choosing muscles, after tapping", "lifted": "Weight workout, after saving", "run": "Run", "map": "Run, map open", "map-far": "Run, map open further", "map-play": "Run, playing the route"}
tabs = {"Home": "home", "Groups": "events", "You": "you", "Maps": "?maps", "Record": "?record"}
back = {"search": "home", "notices": "home", "claude": "home", "settings": "you", "devices": "settings", "weights": "home", "lifted": "home", "add": "home", "post": "home", "menu": "home", "muscles": "weights", "muscles2": "weights"}
rules = {
    "home": {"Add": "menu", "Search": "search", "Notifications": "notices", "Claude": "claude"}, "menu": {"Post": "post", "Photos": "post", "Manual": "add"}, "post": {"Close": "home", "Publish": "posted"}, "add": {"Cancel": "home"},
    "events": {"Challenges": "challenges", "Clubs": "clubs", "Events": "events", "Settings": "settings", "Claude": "claude", "Search": "search", "Find Your": "events"},
    "you": {"Progress": "you", "Activities": "activities", "Gallery": "gallery", "More": "more", "Settings": "settings", "Search": "search", "Add": "add"},
    "settings": {"Connect an app": "devices", "Manage apps": "devices", "AI Assist": "claude", "Claude Live": "claude", "Connect Claude": "claude"},
    "weights": {"Change": "muscles"}, "lifted": {"Change": "muscles"}, "muscles": {"Cancel": "weights", "Save": "weights", "Legs": "muscles2", "Back": "muscles2", "Glutes": "muscles2"}, "muscles2": {"Cancel": "weights", "Save": "lifted"},
    "run": {"Open the map": "map", "Play": "map-play"}, "map": {"3D": "map-play", "Play": "map-play", "Show": "run"}, "map-play": {"Pause": "map", "Show": "run", "Play": "map"}, "map-far": {"Show": "map", "Play": "map-play"}}
rules.update({"feed": rules["home"], "posted": rules["home"], "clubs": rules["events"], "challenges": rules["events"], "activities": rules["you"], "gallery": rules["you"], "more": rules["you"], "more2": rules["you"], "search": {"Morning Run": "run", "Morning Walk": "?this workout"}, "devices": {"AI": "claude"}})
for c in long:
    for n in c[1:]: rules.setdefault(n, rules.get(c[0], {})); back.setdefault(n, back.get(c[0], ""))
back.update({k: "home" for k in ("run", "run1", "run2", "run3", "run4", "map", "map-play", "map-far")})

S = 2  # picture points per screen point
def uri(im, q=84):
    im.save(b := io.BytesIO(), "WEBP", quality=q, method=6)
    return "data:image/webp;base64," + base64.b64encode(b.getvalue()).decode()
def load(n):
    im = Image.open(f"{src}/{n}.png").convert("RGB")
    return im.resize((375 * S, 812 * S), Image.LANCZOS)
# a page that is empty in the picture is a fault of that build
blank = [n for n in have if np.asarray(load(n))[340:1400].std() < 2]; have = [n for n in have if n not in blank]
if blank: print("left out, empty:", blank)
def spots_of(n):
    a = json.load(open(f"{src}/{n}.json")) if os.path.exists(f"{src}/{n}.json") else []
    # the hidden shared page behind the app is not on screen
    cut = [i for i, s in enumerate(a) if s["name"].startswith("Save a picture or copy")]
    return a[cut[-1] + 1:] if cut else a
def target(n, s):
    t = s["name"].strip(); go = tabs.get(t) if s["y"] > 700 else None
    if not go and s["x"] < 30 and s["y"] < 80 and back.get(n) and s["w"] < 60 and not t.startswith("Add"): go = back[n]
    if not go: go = next((g for k, g in rules.get(n, {}).items() if t.startswith(k)), None)
    if not go and n.startswith("set-") and s["y"] < 80: go = "settings"
    if not go and n.startswith("settings"): k = "set-" + t.split(",")[0].lower().replace(" ", "-"); go = k if k in have else None
    if not go and ("Weight Training" in t or "12:01" in t): go = "weights"
    if not go and ("Morning Run" in t or "8:20" in t): go = "run"
    return go if not go or go[0] == "?" or go in have else "?" + title.get(go, go).split(", ")[-1].capitalize()
def moved(a, b, top, end, sa, sb):
    """How far the page went up between two pictures, or None."""
    far = []
    for s in sa:
        same = lambda l: [x for x in l if x["name"] == s["name"]]
        if s["y"] > top and len(same(sa)) == 1 and len(same(sb)) == 1 and s["name"] not in tabs: far.append(round(s["y"] - same(sb)[0]["y"]))
    far = [d for d in far if d]
    # a little more than the pictures overlap leaves a thin empty strip, which is better than an end
    if far and far.count(max(set(far), key=far.count)) > 1 and max(set(far), key=far.count) < end - top + 110: return max(set(far), key=far.count)
    x, y = (np.asarray(i.convert("L").resize((94, 812)), dtype=np.int16)[top:end] for i in (a, b)); n = len(x)
    best = min((float(np.abs(x[d:] - y[:n - d]).mean() if d else np.abs(x - y).mean()), d) for d in range(0, n - 60))
    return best[1] if best[0] < 4 else None

HEAD, TABS = 104, 728
PINNED = ("activities", "gallery", "more", "events", "clubs", "challenges", "search")  # their own tabs stay under the bar
screens = {}; inside = {n: c[0] for c in long for n in c if c[0] in have}
for n in have:
    if inside.get(n, n) != n: continue
    chain = [n] + [m for c in long if c[0] == n for m in c[1:] if m in have]
    pics = [load(m) for m in chain]; spots = [spots_of(m) for m in chain]
    tabbed = any(s["name"] == "Groups" and s["y"] > 700 for s in spots[0]); sheet = n in ("menu", "muscles", "muscles2"); full = n.startswith("map")
    end = TABS if tabbed else 800
    pin = next((round(s["y"]) for s in spots[0] if n in ("you", "activities", "gallery", "more") and s["name"] == "Progress"), None)
    loose = pin is not None and pin > 170  # the tabs of You still lie under the profile, and stick once they reach the bar
    head = 160 if n in PINNED and not loose else HEAD
    tall = 168 if loose else 138 if n == "run" else head + 6
    at, parts = 0, [(0, pics[0], 0, spots[0])]
    for a, b, sa, sp in zip(pics, pics[1:], spots, spots[1:]):
        # the page of the first picture may hold things that do not move, so only the part under the bar is compared
        d = moved(a, b, tall, end, sa, sp)
        if d is None: print("cannot join", n); break
        if d: at += d; parts.append((at, b, tall, sp))
    high = at + end; page = Image.new("RGB", (375 * S, (high + (84 if tabbed else 12 if not (sheet or full) else 0)) * S), parts[-1][1].getpixel((8, (end - 4) * S)))
    for y, im, top, _ in parts: page.paste(im.crop((0, top * S, 375 * S, end * S)), (0, (y + top) * S))
    hits, fixed = [], []
    for y, im, top, sp in parts:
        for s in sp:
            t = s["name"].strip(); go = target(n, s)
            if not go or s["w"] < 5 or s["x"] > 370 or s["y"] > 806: continue
            box = [round(s["x"]), round(s["y"]), round(s["w"]), round(s["h"]), go, t[:60]]
            if tabbed and s["y"] > TABS and t in tabs: 
                if y == 0: fixed.append(box)
            elif s["y"] < head - 6 and not sheet and not full and s["h"] < 66:
                if y == 0: fixed.append(box)
            elif top <= s["y"] + s["h"] / 2 < end:
                box[1] += y
                if not any(h[4:] == box[4:] and abs(h[1] - box[1]) < 12 for h in hits): hits.append(box)
    hits.sort(key=lambda h: -h[2] * h[3])  # small buttons lie on top
    o = {"t": title.get(n, n.replace("set-", "Settings, ").replace("-", " ").capitalize()), "p": uri(page), "h": hits, "f": fixed, "y": page.height // S}
    # buttons over a picture have no bar behind them until the page moves
    if not sheet and not full and n not in ("weights", "lifted", "run"): o["top"] = uri(pics[0].crop((0, 44 * S, 375 * S, head * S))); o["th"] = head - 44
    if n == "run" and "weights" in have:
        bar = load("weights").crop((0, 44 * S, 375 * S, HEAD * S)); o["pin"] = uri(bar); o["at"] = 240; o["ph"] = 60
    if len(parts) > 1 and loose: o["pin"] = uri(parts[1][1].crop((0, 44 * S, 375 * S, (tall - 4) * S))); o["at"] = (pin or 300) - HEAD; o["ph"] = tall - 48
    if tabbed: o["tabs"] = uri(pics[0].crop((21 * S, 730 * S, 354 * S, 792 * S)))
    screens[n] = o
also = {m: c[0] for c in long for m in c[1:]}
for o in screens.values():
    for h in o["h"] + o["f"]: h[4] = also.get(h[4], h[4])
data = json.dumps({"s": screens}, separators=(",", ":")).replace("<", "\\u003c")
open(out + "/index.html", "w").write(open(os.path.join(os.path.dirname(__file__), "preview.html")).read().replace("/*DATA*/null", data))
print(len(screens), "screens from", len(have), "pictures")
