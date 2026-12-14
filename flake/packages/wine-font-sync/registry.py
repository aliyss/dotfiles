#!/usr/bin/env python3
"""Register Adobe Fonts faces in a Wine prefix's system.reg.

usage: registry.py <system.reg> <map.tsv> [<root>...]

<map.tsv> holds one `<key>\t<windows path>` line per face (written by
wine-font-sync). Every key is written into the five Fonts keys Wine consults, an
existing value is re-pointed when the font moved (the adobe-fonts output hash
changes whenever the kit is rebuilt), and every entry of ours that this run does
not write is removed.

<root> names the source directories of this run, as `<name>/share/fonts/<type>`
(see sync.sh). Pruning is scoped to them, which is what lets the Adobe kit and
the local fonts be synced into the same prefix by two activations: each run
removes only the entries of its own sources and leaves the other's alone.
Matching on the output name rather than on the full path is deliberate - the
hash of a rebuilt derivation changes, and the previous run's entries would
otherwise stay behind pointing at the old output.

That last part matters twice over:

* a renamed key would otherwise linger forever, leaving a dead store path in the
  Fonts list - the reason `Auto Pro Bold Regular (TrueType)` had to be
  re-registered after the GDI style rule changed;
* a section header written with single backslashes collapses into one long word
  (`[SoftwareMicrosoftWindows NTCurrentVersionFonts]`), which Wine can never
  read. Older versions of this tool wrote such sections and their contents are
  pruned here too.

Only values that point into one of the `<root>` sources of this run are ever
touched, so Wine's own faces, fonts registered by hand and faces from a
*different* source directory survive.
Everything else in the file is preserved byte for byte, and nothing is written
unless something actually changed.
"""

import re
import sys
from pathlib import Path

# The five Fonts keys, spelled the way the .reg file spells them: a doubled
# backslash in the file is a single backslash in the registry.
SECTIONS = [
    r"Software\\Microsoft\\Windows\\CurrentVersion\\Fonts",
    r"Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts",
    r"Software\\Wow6432Node\\Microsoft\\Windows\\CurrentVersion\\Fonts",
    r"Software\\Wow6432Node\\Microsoft\\Windows NT\\CurrentVersion\\Fonts",
    r"Software\\Wine\\Fonts\\External Fonts",
]

ENTRY = re.compile(r'^"([^"]+)"="([^"]*)"$')


def normalize(value: str) -> str:
    """A .reg value with its doubled backslashes turned back into '/'."""
    return value.replace("\\\\", "/").replace("\\", "/")


def is_ours(value: str, roots: tuple) -> bool:
    """True for a value this tool wrote for one of this run's sources."""
    norm = normalize(value)
    return norm.startswith("Z:/nix/store/") and any(root in norm for root in roots)


def section_name(line: str):
    line = line.strip()
    if line.startswith("[") and "]" in line:
        return line[1 : line.index("]")]
    return None


def read_desired(path: Path) -> dict:
    """key -> windows path, in the order the faces are listed."""
    desired = {}
    for line in path.read_text().splitlines():
        if line.strip():
            key, _, value = line.partition("\t")
            desired[key.strip()] = value.strip()
    return desired


def main() -> int:
    reg_path, map_path = Path(sys.argv[1]), Path(sys.argv[2])
    roots = tuple(sys.argv[3:])
    desired = read_desired(map_path)

    text = reg_path.read_text(errors="ignore")
    eol = "\r" if "\r\n" in text else ""
    lines = text.split("\n")

    # Split into (header, body) groups; the first group has no header because
    # "WINE REGISTRY Version 2" and friends come before the first section.
    groups, header, body = [], None, []
    for line in lines:
        if section_name(line) is not None:
            groups.append((header, body))
            header, body = line, []
        else:
            body.append(line)
    groups.append((header, body))

    dropped, re_pointed, registered = [], [], []
    seen_sections = set()

    for index, (header, body) in enumerate(groups):
        name = section_name(header) if header is not None else None

        if name not in SECTIONS:
            # Not one of Wine's Fonts keys, so nothing here is ever read:
            # either a header written with single backslashes (the form the
            # pre-shared version of this tool used - Wine escapes key separators
            # as \\, so "[Software\Microsoft\..." parses as one long key), or a
            # header that collapsed to a single word. Anything of ours in there
            # goes; the entries are re-created in a real Fonts key below.
            keep = []
            for line in body:
                match = ENTRY.match(line.rstrip("\r"))
                if match and is_ours(match.group(2), roots):
                    dropped.append(match.group(1))
                    continue
                keep.append(line)
            groups[index] = (header, keep)
            continue

        seen_sections.add(name)
        keep, present = [], set()
        for line in body:
            match = ENTRY.match(line.rstrip("\r"))
            if match:
                key, value = match.group(1), match.group(2)
                if is_ours(value, roots) and key not in desired:
                    dropped.append(key)
                    continue
                if key in desired:
                    present.add(key)
                    if value != desired[key]:
                        keep.append(f'"{key}"="{desired[key]}"{eol}')
                        re_pointed.append(key)
                        continue
            keep.append(line)

        new = [key for key in desired if key not in present]
        if new:
            registered.extend(new)
            keep = [f'"{key}"="{desired[key]}"{eol}' for key in new] + keep
        groups[index] = (header, keep)

    # Wine only reads these five keys, so a missing one is a real gap (a prefix
    # created before this tool existed starts with none of the External Fonts
    # keys at all).
    for name in [section for section in SECTIONS if section not in seen_sections]:
        registered.extend(desired)
        groups.append(
            (f"[{name}] 0{eol}", [f'"{key}"="{desired[key]}"{eol}' for key in desired])
        )

    for key in sorted(set(dropped)):
        print(f"wine-font-sync: pruned stale entry {key}", file=sys.stderr)
    for key in re_pointed:
        print(f"wine-font-sync: re-pointed {key}", file=sys.stderr)
    if registered:
        print(
            f"wine-font-sync: registered {len(set(registered))} faces "
            f"in {len(SECTIONS)} Fonts keys",
            file=sys.stderr,
        )

    if dropped or re_pointed or registered:
        out = []
        for header, body in groups:
            if header is not None:
                out.append(header)
            out.extend(body)
        reg_path.write_text("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
