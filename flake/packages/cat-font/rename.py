#!/usr/bin/env python3
"""
Rename the Cat face from "Inter" to "Cat".

The face is still being drawn on top of Inter (Birdfont/SFD in
~/Documents/fonts), and it is installed straight from that directory so there
is no vendored copy to edit. Renaming the file alone would not be enough:
fontconfig and Wine read the name table, where every record still says
"Inter", so the family/style/PS names are rewritten here at build time and the
user's working copy stays untouched.

"A cat font" is the input location, "Cat-Regular" the output name - family
"Cat", style "Regular" and PostScript name "Cat-Regular", following the
`<Family>-<Style>` file naming the other local faces use.
"""

import pathlib
import sys

from fontTools.ttLib import TTFont

FAMILY = "Cat"
STYLE = "Regular"
PS = "Cat-Regular"
FULLNAME = f"{FAMILY} {STYLE}"
VERSION = "Version 1.000"
UNIQUE = f"1.000;NONE;{PS}"

src, dst = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])

tt = TTFont(str(src))
name = tt["name"]

# Only one style, so name IDs 16/17 and 21/22 mirror 1/2 - Windows GDI offers
# just Regular/Bold/Italic/Bold Italic per family and DirectWrite needs the
# typographic pair to agree with them.
records = {
    1: FAMILY,      # family
    2: STYLE,       # subfamily
    3: UNIQUE,      # unique id
    4: FULLNAME,    # full name
    5: VERSION,     # version
    6: PS,          # PostScript name
    16: FAMILY,     # typographic family
    17: STYLE,      # typographic subfamily
    21: FAMILY,     # WWS family
    22: STYLE,      # WWS subfamily
}

for plat, enc, lang in [(1, 0, 0), (3, 1, 1033)]:
    for nid in records:
        try:
            name.removeNames(nameID=nid, platformID=plat, platEncID=enc, langID=lang)
        except Exception:
            pass
    for nid, value in records.items():
        name.setName(value, nid, plat, enc, lang)

os2 = tt["OS/2"]
os2.usWeightClass = 400
os2.fsSelection = 0x40  # REGULAR only: one-weight family
os2.fsType = 0  # installable embedding, matching the other installed faces
tt["head"].macStyle = 0

tt.save(str(dst))
print(f"{src.name} -> {dst.name}  family={FAMILY!r} style={STYLE!r} ps={PS!r}")
