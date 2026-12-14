# Sync font faces into one Wine prefix.
#
#   wine-font-sync <prefix-dir> <fonts-dir> [<fonts-dir>...]
#
# Symlinks every *.otf/*.ttf from each <fonts-dir> into
# <prefix>/drive_c/windows/Fonts, registers each face in the five Fonts keys of
# <prefix>/system.reg under the GDI name pair "<Family> <Style> (TrueType)"
# that Wine itself uses, prunes the entries an earlier run left behind, and
# drops Wine's font cache so the next launch re-enumerates. A prefix that does
# not exist yet is skipped, so this is safe to call from an activation before
# the app has ever been installed.
#
# Several sources are accepted so that one call can cover the Adobe kit and the
# local fonts at once: pruning is scoped to the directories passed in, so two
# activations (profiles/adobe-fonts.nix, profiles/creative.nix) can each sync
# their own source into the same prefix without deleting the other's entries.
#
# Shared by the Affinity prefixes and the LinDobe Flatpak prefix
# (profiles/adobe-fonts.nix) on purpose: the two drifted the first time they
# were written separately, and the CC prefix ended up with stale paths, no
# Segoe UI and only two of the five Fonts keys.
#
# The naming rules, and why the style must not simply be fontconfig's last
# entry, are documented in registry.py next to this script.
set -euo pipefail

prefix=${1:?usage: wine-font-sync <prefix> <fonts-dir> [<fonts-dir>...]}
shift
if [ "$#" -eq 0 ]; then
  echo "wine-font-sync: no font source given" >&2
  exit 2
fi

if [ ! -d "$prefix" ]; then
  echo "wine-font-sync: $prefix does not exist yet - skipping"
  exit 0
fi
if [ ! -f "$prefix/system.reg" ]; then
  echo "wine-font-sync: $prefix has no system.reg yet - skipping"
  exit 0
fi
for dir in "$@"; do
  if [ ! -d "$dir" ]; then
    echo "wine-font-sync: font source $dir is missing" >&2
    exit 1
  fi
done

dest="$prefix/drive_c/windows/Fonts"
mkdir -p "$dest"

# Back up once, before this tool ever edits the registry.
[ -f "$prefix/system.reg.bak.adobe" ] || cp "$prefix/system.reg" "$prefix/system.reg.bak.adobe"

# The faces of every source, as a list, so the two passes below walk the same
# set and a filename with spaces survives.
files=$(mktemp)
map_file=$(mktemp)
trap 'rm -f "$files" "$map_file"' EXIT

roots=()
for dir in "$@"; do
  for ext in otf ttf; do
    for f in "$dir"/*."$ext"; do
      [ -f "$f" ] && printf '%s\n' "$f" >> "$files"
    done
  done
  # Pruning keys on the output name (<name>/share/fonts/<type>) rather than on
  # the hashed store path: a rebuilt derivation moves the path, and matching the
  # hash would leave the previous run's entries pointing at the old output.
  roots+=("$(printf '%s' "$dir" | sed 's|^/nix/store/[^-]*-||')")
done

# 1. The face files. A store symlink, so a hash bump re-points instead of
#    copying, and Wine finds the file the registry entry names.
faces=0
while IFS= read -r f; do
  faces=$((faces + 1))
  base=$(basename "$f")
  if [ -e "$dest/$base" ] && [ "$(readlink "$dest/$base" 2>/dev/null)" = "$f" ]; then
    continue
  fi
  ln -sf "$f" "$dest/$base" 2>/dev/null || cp -n "$f" "$dest/$base" 2>/dev/null || true
done < "$files"
echo "wine-font-sync: $faces faces in $dest"

# 2. Build the key -> path map. fc-query lists one family/style entry per
#    language in the name table, so:
#      * one family entry  -> the style list is translations of a single style,
#        and the first entry is the English one (Regular,Normal / Bold,Gras);
#      * two family entries -> the font declares a typographic family and a GDI
#        family, and the last style belongs to the last family
#        (Black Italic 1,Regular / Light,Regular).
#    Taking the last entry unconditionally is what produced keys such as
#    "Segoe UI Gras (TrueType)" from Microsoft's localised name records.
entries() { printf '%s\n' "$1" | tr ',' '\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }

while IFS= read -r f; do
  family_raw=$(fc-query -f '%{family}\n' "$f" | head -n1)
  style_raw=$(fc-query -f '%{style}\n' "$f" | head -n1)
  family=$(entries "$family_raw" | tail -n1)
  if [ "$(entries "$family_raw" | head -n1)" = "$family" ]; then
    style=$(entries "$style_raw" | head -n1)
  else
    style=$(entries "$style_raw" | tail -n1)
  fi
  [ -n "$family" ] || family=$(entries "$family_raw" | head -n1)
  [ -n "$style" ] || style=$(entries "$style_raw" | head -n1)
  # A .reg value spells a path with doubled backslashes, and Wine maps / to Z:.
  winpath=$(printf '%s' "$f" | sed 's|/|\\\\|g; s|^|Z:|')
  printf '%s %s (TrueType)\t%s\n' "$family" "$style" "$winpath" >> "$map_file"
done < "$files"

# 3. Register, re-point and prune in one pass. The roots tell registry.py which
#    entries belong to this run; anything else in the Fonts keys is left alone.
python3 "$WINE_FONT_SYNC_REGISTRY_PY" "$prefix/system.reg" "$map_file" "${roots[@]}"

# 4. Wine builds its font list once and caches it next to the prefix; dropping
#    the cache makes the next launch re-enumerate (and re-read system.reg).
rm -f "$prefix/.win32-font-cache" "$dest"/*.cache 2>/dev/null || true
