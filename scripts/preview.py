#!/usr/bin/env python3
"""Makes the preview page from the simulator pictures: python3 scripts/preview.py <folder with png and json> <new folder>

The page shows the real pictures of the app. The buttons in them can be tapped, and swiping up and down goes through a long screen.
The pictures only hold the invented log (-demo)."""
import base64, io, json, os, sys
from PIL import Image

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
have = sorted(f[:-4] for f in os.listdir(src) if f.endswith(".png"))
long = [["you", "progress1", "progress2", "progress3", "progress4"], ["settings", "settings1", "settings2", "settings3"], ["run", "run1", "run2", "run3", "run4"], ["home", "feed", "feed2"], ["more", "more2"]]
title = {"home": "Home", "feed": "Home, further down", "menu": "Add menu", "post": "New post", "posted": "After posting", "add": "Add Activity", "search": "Search", "notices": "Notifications", "claude": "Claude Live Link", "events": "Groups, Events", "clubs": "Groups, Clubs",
         "challenges": "Groups, Challenges", "you": "You, Progress", "activities": "You, Activities", "gallery": "You, Gallery", "more": "You, More", "settings": "Settings", "devices": "Manage Devices", "weights": "Weight workout", "muscles": "Choosing muscles",
         "muscles2": "Choosing muscles, after tapping", "weights2": "Weight workout, after saving", "run": "Run", "map": "Run, map open", "map-far": "Run, map open further", "map-play": "Run, playing the route"}
tabs = {"Home": "home", "Groups": "events", "You": "you", "Maps": "?maps", "Record": "?record"}
back = {"search": "home", "notices": "home", "claude": "home", "settings": "you", "devices": "settings", "weights": "home", "weights2": "home", "add": "home", "post": "home", "menu": "home", "muscles": "weights", "muscles2": "weights"}
rules = {
    "home": {"Add": "menu", "Search": "search", "Notifications": "notices", "Claude": "claude"}, "menu": {"Post": "post", "Photos": "post", "Manual": "add"}, "post": {"Close": "home", "Publish": "posted"}, "add": {"Cancel": "home"},
    "events": {"Challenges": "challenges", "Clubs": "clubs", "Events": "events", "Settings": "settings", "Claude": "claude", "Search": "search", "Find Your": "events"},
    "you": {"Progress": "you", "Activities": "activities", "Gallery": "gallery", "More": "more", "Settings": "settings", "Search": "search", "Add": "add"},
    "settings": {"Connect an app": "devices", "Manage apps": "devices", "AI Assist": "claude", "Claude Live": "claude", "Connect Claude": "claude"},
    "weights": {"Change": "muscles"}, "weights2": {"Change": "muscles"}, "muscles": {"Cancel": "weights", "Save": "weights", "Legs": "muscles2", "Back": "muscles2", "Glutes": "muscles2"}, "muscles2": {"Cancel": "weights", "Save": "weights2"},
    "run": {"Open the map": "map", "Play": "map-play"}, "map": {"3D": "map-play", "Play": "map-play", "Show": "run"}, "map-play": {"Pause": "map", "Show": "run", "Play": "map"}, "map-far": {"Show": "map", "Play": "map-play"}}
rules.update({"feed": rules["home"], "posted": rules["home"], "clubs": rules["events"], "challenges": rules["events"], "activities": rules["you"], "gallery": rules["you"], "more": rules["you"], "more2": rules["you"], "search": {"Morning Run": "run", "Morning Walk": "?this workout"}, "devices": {"AI": "claude"}})
for c in long:
    for n in c[1:]: rules.setdefault(n, rules.get(c[0], {})); back.setdefault(n, back.get(c[0], ""))
back.update({k: "home" for k in ("run", "run1", "run2", "run3", "run4", "map", "map-play", "map-far")})

screens = {}
for n in have:
    im = Image.open(f"{src}/{n}.png").convert("RGB"); w = 750; im.resize((w, round(im.height * w / im.width)), Image.LANCZOS).save(b := io.BytesIO(), "WEBP", quality=84, method=6)
    spots = json.load(open(f"{src}/{n}.json")) if os.path.exists(f"{src}/{n}.json") else []
    # the hidden shared page behind the app is not on screen
    cut = [i for i, s in enumerate(spots) if s["name"].startswith("Save a picture or copy")]
    if cut: spots = spots[cut[-1] + 1:]
    hits = []
    for s in spots:
        t = s["name"].strip()
        if not (0 <= s["y"] < 790 and s["x"] < 370 and s["w"] > 4): continue
        go = tabs.get(t) if s["y"] > 700 else None
        if not go and s["x"] < 30 and s["y"] < 80 and back.get(n) and s["w"] < 60 and not t.startswith("Add"): go = back[n]
        if not go: go = next((g for k, g in rules.get(n, {}).items() if t.startswith(k)), None)
        if not go and n.startswith("set-") and s["y"] < 80: go = "settings3"
        if not go and n.startswith("settings"): k = "set-" + t.split(",")[0].lower().replace(" ", "-"); go = k if k in have else None
        if not go and "Weight Training" in t: go = "weights"
        if not go and "Run" in t.split(",")[0] or not go and "Morning Run" in t: go = "run"
        if not go and "8:20" in t: go = "run"
        if not go and "12:01" in t: go = "weights"
        if go and (go[0] == "?" or go in have): hits.append([round(s["x"]), round(s["y"]), round(s["w"]), round(s["h"]), go, t[:60]])
    screens[n] = {"t": title.get(n, n.replace("set-", "Settings, ").replace("-", " ").replace("run", "Run, part ").capitalize()), "h": hits, "p": "data:image/webp;base64," + base64.b64encode(b.getvalue()).decode()}
data = json.dumps({"s": screens, "long": [[n for n in c if n in have] for c in long]}, separators=(",", ":")).replace("<", "\\u003c")
open(out + "/index.html", "w").write(open(os.path.join(os.path.dirname(__file__), "preview.html")).read().replace("/*DATA*/null", data))
print(len(have), "screens")
