# Adobe Fonts (Typekit kit whl2slc) – Auto Pro and the kit's other families

Extractor that **fetches** `https://use.typekit.net/whl2slc.css` at **build time** (FOD, not vendored) and retags the web OTFs to match the InDesign IDML:

* Source kit: `whl2slc` – 24 styles of **Auto Pro** (Underware, Version 2.500/2.502) used in `~/Downloads/Text d_Auto Pro_Black.idml`
* The same kit also publishes **Segoe UI** (12 styles, weights 200–900 plus
  italics). Affinity's own UI asks for Segoe UI and no nixpkgs package provides
  it (`corefonts` is Arial/Tahoma/Georgia/Trebuchet/Verdana, `vista-fonts` is
  Calibri/Cambria/Candara/Consolas/Constantia/Corbel), so those faces are
  installed from here as well. They are named from the kit's CSS metadata by a
  separate path in `retag.py`, which leaves the Auto Pro naming untouched; note
  they are TrueType (glyf) where Auto Pro is CFF.
* Deliverable: `AutoPro-*.otf` with `family="Auto Pro"` and correct `FontStyleName` / `PostScriptName` (e.g. `AutoPro-BlackItalic1`) – validated against `Resources/Fonts.xml`
* Web OTFs are deliberately stripped (`family=""`, `ps="-"`) – retag reads `CFF FontName` and rewrites the `name` table via `fontTools` (`packages/adobe-fonts/retag.py`).
* `retag.py` also sets `OS/2.fsType = 0` (installable embedding). The Typekit **web** kit ships `fsType = 0x0002` ("Restricted License embedding" → must not be embedded), which makes PDF exporters such as Affinity refuse to embed Auto Pro and fall back to **converting the text to curves**. With `fsType = 0` Affinity embeds the font as live text, exactly like InDesign does with the Adobe desktop fonts. (Requires a desktop licence for Auto Pro.)

## Layout

```
flake/packages/adobe-fonts/
  default.nix  – FOD mkDerivation, fetches kit.css + 36× /af/.../a? (opentype), retags, installs to $out/share/fonts/opentype
  retag.py     – fontTools retag logic (PS_TO_META hard-coded from IDML)
  update.sh    – updates outputHash after Adobe rotates af/ hashes
  README.md
```

## How it installs

The derivation output is the **single source of truth** – no second, hand-generated
copy under `~/.local/share/fonts`. (That duplicate had different bytes for the same
`Auto Pro` family and left fontconfig with 48 conflicting faces instead of 24.)

* **System** (`flake/modules/fonts/default.nix`): `fonts.packages += adobeFonts` when `aliyss.adobeFonts.enable` (default `true`) → `fontconfig` system-wide.
* **Affinity Wine** (`flake/home-manager/profiles/adobe-fonts.nix` `adobeFontsWine` activation): symlinks every `*.otf` from the derivation into
  `~/.local/share/affinity/drive_c/windows/Fonts`,
  `~/.local/share/affinity-v3/drive_c/windows/Fonts`,
  `~/.wine/drive_c/windows/Fonts`, registers them in `system.reg` and runs `fc-cache`.
  It also removes the legacy `~/.local/share/fonts/adobe` duplicate. Mirrors the ICC sync in `profiles/creative.nix` `eciIccWine`.
  Registration uses the GDI name pair (`<Family> <Style> (TrueType)` in all five
  `Fonts` keys), plus a prune pass that drops the entries it no longer writes and
  anything sitting under a section header Wine cannot read (the old activation
  wrote single-backslash headers, which parse as one long key). This lives in
  `flake/packages/wine-font-sync` and is shared by the Affinity prefixes and the
  LinDobe Flatpak prefix (`flake/home-manager/profiles/adobe-fonts.nix`), so they
  cannot drift again. The naming rules — including why taking the last
  `fc-query` style entry produced French keys for Segoe UI — are documented in
  that package.

## Updating

Adobe rotates `af/` hashes sporadically (kit last published `2026-09-17` per kit.css header). When `nixos-rebuild` fails with `hash mismatch had ... got ...`:

```bash
cd ~/.config/flake/packages/adobe-fonts
./update.sh whl2slc    # fetches expected hash and patches default.nix outputHash
# or manually:
nix build --impure --expr '(import <nixpkgs> {}).callPackage ./default.nix { kitId="whl2slc"; }' 2>&1 | grep got:
# copy sha256-... into default.nix outputHash
```

Then `nixos-rebuild --flake .#aliyss-bequitta` / `home-manager switch`.

## Verify

```bash
fc-list | grep -ci "Auto Pro"
# → 24 (a single source; 48 means the legacy duplicate came back)
fc-list | grep -ci "Segoe UI"
# → 12 (the kit's other family; the *system* fontconfig only carries it after nixos-rebuild)
ls -l ~/.local/share/affinity-v3/drive_c/windows/Fonts/SegoeUI-*.otf
# → symlinks into /nix/store/...-adobe-fonts-.../share/fonts/opentype
ls -l ~/.local/share/affinity-v3/drive_c/windows/Fonts/AutoPro-*.otf
# → symlinks into /nix/store/...-adobe-fonts-.../share/fonts/opentype
python3 -c "from fontTools.ttLib import TTFont; print(hex(TTFont('AutoPro-Black.otf')['OS/2'].fsType))"
# → 0x0 (embeddable; 0x2 means Affinity will outline your text again)
# Open Affinity Designer/Photo – Typography panel should list Auto Pro without substitution
# Open ~/Downloads/Text\ d_Auto\ Pro_Black.idml – no Myriad/LegacySerif substitution
```

## License

Adobe Fonts EULA – fonts are **not redistributed** via the Nix cache. The derivation fetches from `use.typekit.net` at build time; do not commit `*.otf` to git. Keep kit private if required (`aliyss.adobeFonts.kitId` is in `modules/options.nix:16` and can be overridden in `local.nix`).

## IDML reference

`Resources/Fonts.xml` in the IDML declares 24 Auto Pro fonts (Status Installed):

```
AutoPro-Light, LightSmallCaps, LightItalic1/2/3, LightItalicSmallCaps,
AutoPro-Regular, … Bold … Black … (each with SmallCaps + Italic1/2/3 variants)
```

Used in stories: `Black`, `Black Italic 1`, `Black Italic 2` (see `Stories/Story_*.xml`).
