#!/usr/bin/env python3
import os
import re
import sys
import urllib.request

out_dir = sys.argv[1] if len(sys.argv) > 1 else "android/app/src/main/assets/fonts"
os.makedirs(out_dir, exist_ok=True)

FONTS = {
    # DepthPix Cartoon / Bubble / Comic / Brush Fonts
    "Fredoka": "Fredoka:700",
    "Titan_One": "Titan+One:400",
    "Bangers": "Bangers:400",
    "Luckiest_Guy": "Luckiest+Guy:400",
    "Permanent_Marker": "Permanent+Marker:400",
    "Rubik_Bubbles": "Rubik+Bubbles:400",
    # iPhone Lock Screen Style Matches
    "Inter": "Inter:700",
    "Onest": "Onest:700",
    "Nunito": "Nunito:800",
    "Newsreader": "Newsreader:700",
    "DM_Sans": "DM+Sans:700",
    "Manrope": "Manrope:800",
    # Gujarati Fonts
    "Noto_Sans_Gujarati": "Noto+Sans+Gujarati:700",
    "Noto_Serif_Gujarati": "Noto+Serif+Gujarati:700",
    "Baloo_Bhai_2": "Baloo+Bhai+2:800",
    "Anek_Gujarati": "Anek+Gujarati:700",
    "Hind_Vadodara": "Hind+Vadodara:700",
    "Shrikhand": "Shrikhand:400",
    "Rasa": "Rasa:700",
    # Studio Display
    "Playfair_Display": "Playfair+Display:700",
    "Outfit": "Outfit:800",
    "Anton": "Anton:400",
    "Bebas_Neue": "Bebas+Neue:400",
    "Orbitron": "Orbitron:700",
}

for fname, family_param in FONTS.items():
    dest = os.path.join(out_dir, f"{fname}.ttf")
    try:
        url = f"https://fonts.googleapis.com/css?family={family_param}"
        req = urllib.request.Request(url, headers={"User-Agent": "Python-urllib/3.11"})
        css = urllib.request.urlopen(req, timeout=15).read().decode("utf-8", errors="ignore")
        match = re.search(r"url\((https://[^)]+\.ttf)\)", css)
        if match:
            urllib.request.urlretrieve(match.group(1), dest)
            print(f"[OK] {fname}.ttf ({os.path.getsize(dest)} bytes)")
        else:
            print(f"[SKIP] No TTF url found for {fname}")
    except Exception as e:
        print(f"[WARN] Could not fetch {fname}: {e}")
