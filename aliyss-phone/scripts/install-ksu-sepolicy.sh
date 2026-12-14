#!/usr/bin/env bash
set -euo pipefail

# install-ksu-sepolicy.sh — install the repository's KernelSU sepolicy modules.
#
# Each module lives in aliyss-phone/ksu/<id>/ as module.prop + sepolicy.rule,
# the same two files a KernelSU module carries. They cannot be declared as
# plain Nix files: KernelSU reads /data/adb/modules at boot, outside the
# chroot, where /nix does not exist. This script copies them in with su, so the
# rules stay versioned in the repo and update-home re-applies them on every
# switch.
#
# Reboot after a change: KernelSU loads sepolicy.rule once, at boot.
#
# Usage: bash scripts/install-ksu-sepolicy.sh
# Env:   REPO_DIR (default ~/.config), KSU_MODULES (default /data/adb/modules)

REPO_DIR="${REPO_DIR:-$HOME/.config}"
KSU_MODULES="${KSU_MODULES:-/data/adb/modules}"
CHANGED=0

for src in "$REPO_DIR"/aliyss-phone/ksu/*/; do
  [ -f "$src/module.prop" ] || continue
  id="$(sed -n 's/^id=//p' "$src/module.prop" | head -n1)"
  [ -n "$id" ] || continue
  dst="$KSU_MODULES/$id"

  current="$(su -c "cat '$dst/sepolicy.rule'" 2>/dev/null || true)"
  desired="$(cat "$src/sepolicy.rule")"
  if [ "$current" = "$desired" ] && su -c "test -f '$dst/module.prop'" 2>/dev/null; then
    continue
  fi

  echo "Installing KernelSU module: $id"
  if ! su -c "mkdir -p '$dst' && cp '$src/module.prop' '$src/sepolicy.rule' '$dst/' && chmod 644 '$dst/module.prop' '$dst/sepolicy.rule'" 2>/dev/null; then
    echo "!! could not install $id (no su, or no KernelSU modules dir)" >&2
    continue
  fi
  CHANGED=1
done

if [ "$CHANGED" = 1 ]; then
  echo "KernelSU sepolicy module updated — reboot the phone to apply it."
else
  echo "KernelSU sepolicy modules already up to date."
fi
