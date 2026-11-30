#!/usr/bin/env python3
"""Download player photos (Wikimedia Commons) and club crests (Wikipedia) for the real-clubs mode.
Run once after installing:  python3 tools/fetch_assets.py
Files go to ~/Library/Application Support/FootballManager/{Photos,Logos}. Re-running skips what already exists.
Photos are freely licensed (see each file's Commons page); crests are club trademarks, used here for private, non-commercial use."""
import json, os, re, sys, time, urllib.parse, urllib.request

UA = "FootballManagerAssets/0.0.5 (personal project)"
BASE = os.path.expanduser("~/Library/Application Support/FootballManager")
DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "FootballManager", "Resources", "real_world.json")
if not os.path.exists(DATA):
    DATA = "/Applications/FootballManager.app/Contents/Resources/real_world.json"
data = json.load(open(DATA))

def get(url, binary=False, tries=4):
    for t in range(tries):
        try:
            r = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=40).read()
            return r if binary else json.loads(r)
        except Exception:
            time.sleep(2 * (t + 1))
    return None

# ---- motion-capture character (idle / walk / run clips) used to animate the 3D players
models = os.path.join(BASE, "Models"); os.makedirs(models, exist_ok=True)
mo = os.path.join(models, "mocap.glb")
if not os.path.exists(mo):
    g = get("https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/Xbot.glb", binary=True)
    if g and len(g) > 100000: open(mo, "wb").write(g); print("mocap.glb downloaded (Mixamo X Bot clips via three.js examples; Adobe/Mixamo terms apply, personal use)")
    else: print("could not download mocap.glb; the game will use procedural gait")
else: print("mocap.glb present")

av = os.path.join(models, "avatar.glb")
if not os.path.exists(av):
    g = get("https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/models/gltf/readyplayer.me.glb", binary=True)
    if g and len(g) > 100000: open(av, "wb").write(g); print("avatar.glb downloaded (Ready Player Me sample avatar via the three.js examples repo; personal use)")
    else: print("could not download avatar.glb; the game will use the built-in procedural players")
else: print("avatar.glb present")

# ---- photographic pitch detail + night HDRI (CC0, Poly Haven)
for name, url in [("pitch_diffuse.jpg", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/grass_ground/grass_ground_diff_1k.jpg"),
                  ("pitch_normal.jpg", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/grass_ground/grass_ground_nor_gl_1k.jpg"),
                  ("pitch_rough.jpg", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/grass_ground/grass_ground_rough_1k.jpg"),
                  ("stadium.hdr", "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/moonlit_golf_1k.hdr")]:
    out = os.path.join(models, name)
    if not os.path.exists(out):
        g = get(url, binary=True)
        if g and len(g) > 50000: open(out, "wb").write(g); print(name, "downloaded (CC0, polyhaven.com)")

# ---- player photos
photos = os.path.join(BASE, "Photos"); os.makedirs(photos, exist_ok=True)
todo = [p for p in data["players"] if p.get("img")]
ok = 0
for i, p in enumerate(todo):
    out = os.path.join(photos, p["name"].replace("/", "-") + ".jpg")
    if os.path.exists(out): ok += 1; continue
    img = get(p["img"] + "?width=240", binary=True)
    if img and len(img) > 500: open(out, "wb").write(img); ok += 1
    time.sleep(0.4)
    if i % 50 == 0: print(f"photos {i}/{len(todo)}", flush=True)
print(f"{ok}/{len(todo)} player photos available")

# ---- club crests (infobox image from each club's Wikipedia page)
logos = os.path.join(BASE, "Logos"); os.makedirs(logos, exist_ok=True)
api = lambda **k: "https://en.wikipedia.org/w/api.php?" + urllib.parse.urlencode({**k, "format": "json"})
got = 0
for c in data["clubs"]:
    out = os.path.join(logos, c["name"] + ".png")
    if os.path.exists(out): got += 1; continue
    time.sleep(1.2)
    d = None
    for t in (c["name"] + " F.C.", c["name"] + " A.F.C.", c["name"]):
        d = get(api(action="parse", page=t, prop="wikitext", section=0, redirects=1))
        if d and "parse" in d: break
    wt = (d or {}).get("parse", {}).get("wikitext", {}).get("*", "")
    m = re.search(r"\|\s*(?:image|logo|crest|clubbadge)\s*=\s*\[?\[?(?:File:|Image:)?([^\n|\]]+\.(?:svg|png|jpg|jpeg|gif))", wt, re.I)
    if not m: continue
    info = get(api(action="query", titles="File:" + m.group(1).strip(), prop="imageinfo", iiprop="url", iiurlwidth=300))
    pg = list((info or {}).get("query", {}).get("pages", {}).values())
    if pg and "imageinfo" in pg[0]:
        u = pg[0]["imageinfo"][0].get("thumburl") or pg[0]["imageinfo"][0]["url"]
        img = get(u, binary=True)
        if img and len(img) > 500: open(out, "wb").write(img); got += 1
print(f"{got}/{len(data['clubs'])} club crests available (clubs without one use a drawn crest)")
