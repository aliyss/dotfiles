#!/usr/bin/env python3
"""
Install Adobe's real Adobe Clean UX faces under the family InDesign asks for.

InDesign 2027 (dvaui.dll) looks for a family named "Adobe Clean UX", but the
OTFs Adobe ships in its AdobeCleanUX/ folder carry the internal family
"Adobe Clean" (with Light and SemiCondensed split into their own families).
The webfont that previously filled the gap was a single-weight conversion, so
this rewrites the name tables of the real Adobe faces instead: real outlines,
all ten shipped styles, registered as "Adobe Clean UX".

GDI allows four members per family, so the core styles stay in
"Adobe Clean UX" and Light / SemiCondensed become their own families. Their
typographic family (name IDs 16/17) carries the same name as the GDI family:
leaving it as "Adobe Clean UX" makes fontconfig list both names, and
wine-font-sync then folds SemiCondensed Regular onto the same registry key as
Regular, overwriting the face the UI actually asks for.
"""

import pathlib
import sys

from fontTools.ttLib import TTFont

FAMILY = "Adobe Clean UX"
VERSION = "Version 1.000"

# suffix: (family suffix, RIBBI subfamily, weight, fsSelection, macStyle)
STYLES = {
    "Regular": ("", "Regular", 400, 0x40, 0x00),
    "It": ("", "Italic", 400, 0x01, 0x02),
    "Bold": ("", "Bold", 700, 0x20, 0x01),
    "BoldIt": ("", "Bold Italic", 700, 0x21, 0x03),
    "Light": (" Light", "Regular", 300, 0x40, 0x00),
    "LightIt": (" Light", "Italic", 300, 0x01, 0x02),
    "SemiCn": (" SemiCondensed", "Regular", 400, 0x40, 0x00),
    "SemiCnIt": (" SemiCondensed", "Italic", 400, 0x01, 0x02),
    "BoldSemiCn": (" SemiCondensed", "Bold", 700, 0x20, 0x01),
    "BoldSemiCnIt": (" SemiCondensed", "Bold Italic", 700, 0x21, 0x03),
}

src, dst = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])

stem = src.stem
suffix = stem.split("-", 1)[1] if "-" in stem else "Regular"
if suffix not in STYLES:
    sys.exit(f"rename-adobe-clean-ux: unknown style in {src.name}")

family_suffix, subfamily, weight, fs_selection, mac_style = STYLES[suffix]

family = FAMILY + family_suffix
ps_name = f"AdobeCleanUX-{suffix}"
full_name = f"{family} {subfamily}"
unique_id = f"1.000;ADBE;{ps_name}"

records = {
    1: family,    # family
    2: subfamily,  # subfamily
    3: unique_id,  # unique id
    4: full_name,  # full name
    5: VERSION,    # version
    6: ps_name,    # PostScript name
    16: family,    # typographic family
    17: subfamily,  # typographic subfamily
    21: family,    # WWS family
    22: subfamily,  # WWS subfamily
}

tt = TTFont(str(src))
name = tt["name"]

for plat, enc, lang in [(1, 0, 0), (3, 1, 1033)]:
    for nid in list(records) + [18]:  # 18 = stale compatible full name
        name.removeNames(nameID=nid, platformID=plat, platEncID=enc, langID=lang)
    for nid, value in records.items():
        name.setName(value, nid, plat, enc, lang)

os2 = tt["OS/2"]
os2.usWeightClass = weight
os2.fsSelection = fs_selection
tt["head"].macStyle = mac_style

# The CFF table carries its own FontName; keep it in step with the name table.
if "CFF " in tt:
    cff = tt["CFF "].cff
    if cff.fontNames:
        cff.fontNames[0] = ps_name
    for top in cff.topDictIndex:
        top.FontName = ps_name

tt.save(str(dst))
print(f"{src.name} -> {dst.name}  family={family!r} style={subfamily!r} ps={ps_name!r}")
