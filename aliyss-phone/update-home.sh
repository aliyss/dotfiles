#!/usr/bin/env bash
set -euo pipefail

# update-home.sh — build + activate the phone's home-manager config from the
# dotfiles flake. Run on the phone (any cwd); requires nix-install.sh to have
# bootstrapped Nix first.
#
# Applies the shared central theme (flake/lib/theme.nix) to:
#   ~/.termux/colors.properties      (Termux colors)
#   ~/.config/fish/config.fish       (fish config)
# plus the phone home packages.
#
# Usage:   bash update-home.sh
# Options (env vars):
#   REPO_DIR   path to the dotfiles checkout  (default ~/.config)
#   PULL       pull the repo first            (default 1)

REPO_DIR="${REPO_DIR:-$HOME/.config}"
PULL="${PULL:-1}"
export PATH="$HOME/.local/bin:$PATH"

log() { printf '\n\033[1;34m== %s ==\033[0m\n' "$*"; }

if [ ! -f "$REPO_DIR/flake/flake.nix" ]; then
  echo "dotfiles checkout not found at $REPO_DIR" >&2
  echo "bootstrap it first: bash <(curl -fsSL https://raw.githubusercontent.com/aliyss/dotfiles/master/aliyss-phone/nix-install.sh)" >&2
  exit 1
fi

if [ "$PULL" = "1" ] && [ -d "$REPO_DIR/.git" ]; then
  log "Pulling latest dotfiles"
  git -C "$REPO_DIR" pull --ff-only || echo "  (pull failed — switching anyway)" >&2
fi

log "Switching home-manager config: aliyss-termux"
# Nix runs with `sandbox = false`, where builders without an explicit HOME get
# the shared /homeless-shelter (created inside the chroot rootfs at
# $HOME/.nix/rootfs/homeless-shelter on the host); Nix refuses to build if it
# already exists (purity check), so clear it before each switch. Builders may
# leave read-only trees (Go module caches) that need chmod first; if that still
# fails, try a root cleanup via su (chroot path is /homeless-shelter).
for p in "$HOME/.nix/rootfs/homeless-shelter" "/homeless-shelter"; do
  chmod -R u+w "$p" 2>/dev/null || true
  rm -rf "$p" 2>/dev/null || true
done
if [ -d "$HOME/.nix/rootfs/homeless-shelter" ]; then
  su -c "chmod -R u+w /homeless-shelter 2>/dev/null; rm -rf /homeless-shelter 2>/dev/null || true" 2>/dev/null || true
  chmod -R u+w "$HOME/.nix/rootfs/homeless-shelter" 2>/dev/null || true
  rm -rf "$HOME/.nix/rootfs/homeless-shelter" 2>/dev/null || true
fi
# Also ensure the chroot view is clean (post-build-hook does the same after each derivation)
"$HOME/.nix/bin/nix-chroot" /bin/sh -c "chmod -R u+w /homeless-shelter 2>/dev/null; rm -rf /homeless-shelter 2>/dev/null || true" 2>/dev/null || true
if [ -x "$HOME/.nix-profile/bin/home-manager" ]; then
  (
    cd "$REPO_DIR/flake"
    home-manager switch --flake ".#aliyss-termux" "$@"
  )
else
  # First switch: the profile doesn't have home-manager yet (the activation
  # installs its own `home-manager-path`), so run it out of nixpkgs.
  (
    cd "$REPO_DIR/flake"
    nix run nixpkgs#home-manager -- switch --flake ".#aliyss-termux" "$@"
  )
fi

log "Reloading Termux colors"
termux-reload-settings 2>/dev/null || true

log "Wrapping installed tools for the Termux shell"
bash "$(dirname "$0")/ensure-nix-wrappers.sh"

log "Installing KernelSU sepolicy modules"
bash "$(dirname "$0")/scripts/install-ksu-sepolicy.sh" \
  || echo "  (sepolicy install failed — continuing)" >&2

log "Done. Phone config applied."
