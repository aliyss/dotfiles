#!/usr/bin/env python3
"""Point a Wine prefix at a display driver, or put it back on Wine's default.

Wine picks its display driver from a comma-separated preference list in
HKCU\\Software\\Wine\\Drivers ("Graphics").  On a HiDPI Wayland session the X11
driver is the blurry one: XWayland hands the app a 1x surface and the compositor
then doubles it, so Wine's self-drawn UI (panels, icons, text) is upscaled
rather than re-rasterised.  The Wayland driver renders through the compositor
instead and paints at the monitor's real resolution, which keeps the UI crisp at
the same physical size.

The value has to live in the prefix's registry, not in a launcher's environment:
Wine reads it while bringing up the display driver, before any wrapper of ours
runs, and affinity-nix's runner launches wine itself.  `Graphics` is per-user
(HKCU), so it belongs in user.reg.

usage: set-graphics-driver.py <wayland|x11|x11,wayland|default> <prefix>...

`default` deletes the value so Wine falls back to its built-in preference list,
which is the cleanest revert.

Prefixes it actually changed are printed to stdout, one path per line; anything
informational goes to stderr.  Callers use that to decide whether a running
wineserver has to be stopped, since Wine rewrites user.reg from memory when its
server exits and would otherwise drop the new value.

Caveat worth remembering: upstream's Wayland driver still does not implement
cross-process rendering, so CEF/Chromium-based windows (Adobe's CC app, Steam,
CEP panels) can come up blank under it.  Apps that draw their own UI with GDI
are unaffected.
"""
import pathlib
import re
import sys

DRIVERS = ("Software", "Wine", "Drivers")
KEY = "Graphics"
# A .reg file escapes backslashes, so a key path is written doubled:
# [Software\\Wine\\Drivers].  Writing a single backslash is not a harmless
# shorthand - the parser reads it as an escape and the section collapses to
# "SoftwareWineDrivers", which Wine then silently ignores.
BS = chr(92) * 2
USAGE = "usage: set-graphics-driver.py <wayland|x11|x11,wayland|default> <prefix>..."


def eprint(*args):
    print("wine-driver:", *args, file=sys.stderr)


def is_drivers_section(line):
    """True for the exact HKCU\\Software\\Wine\\Drivers key, nothing deeper.

    Sections are written with a varying number of backslashes depending on the
    writer (Wine doubles them, and so do we), so split on any run of backslashes
    and compare the path components.  Matching on the words alone would also
    catch unrelated keys that merely contain them - most notably
    Software\\Wine\\Drivers\\winepulse.drv\\devices\\*, which every prefix has.
    """
    if not line.startswith("["):
        return False
    name = line[1:].rsplit("]", 1)[0]
    return re.split(r"\\+", name) == list(DRIVERS)


def patch(user_reg, value):
    """Set (value) or delete (None) the Graphics entry.  True if changed."""
    path = pathlib.Path(user_reg)
    original = path.read_text(errors="ignore")
    lines = original.split("\n")
    out, in_section, seen, found = [], False, False, False
    for line in lines:
        if line.startswith("["):
            # Leaving the section: insert the key if we never saw it there.
            if in_section and value is not None and not seen:
                out.append(f'"{KEY}"="{value}"')
            in_section = is_drivers_section(line)
            found = found or in_section
            seen = False
            out.append(line)
            continue
        if in_section and line.startswith(f'"{KEY}"='):
            seen = True
            # Keep the line only when we are setting a value.
            if value is not None:
                out.append(f'"{KEY}"="{value}"')
            continue
        out.append(line)
    if in_section and value is not None and not seen:
        out.append(f'"{KEY}"="{value}"')
    if value is not None and not found:
        # Prefix has never had a Drivers section (freshly created): add one.
        if out and out[-1] == "":
            out.pop()
        out += ["", f"[{BS.join(DRIVERS)}] 0", f'"{KEY}"="{value}"', ""]

    text = "\n".join(out)
    if text == original:
        return False
    path.write_text(text)
    return True


def main(argv):
    if len(argv) < 3:
        eprint(USAGE)
        return 2

    driver = argv[1]
    value = None if driver == "default" else driver
    for prefix in argv[2:]:
        user_reg = pathlib.Path(prefix) / "user.reg"
        if not user_reg.is_file():
            eprint(f"no prefix at {prefix}, skipped")
            continue
        if patch(user_reg, value):
            eprint(f"{prefix} -> Graphics={driver}")
            print(prefix)
        else:
            eprint(f"{prefix} already at Graphics={driver}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
