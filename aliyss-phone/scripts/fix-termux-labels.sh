#!/usr/bin/env bash
set -euo pipefail

# fix-termux-labels.sh — give the Termux prefix the app's SELinux categories
# back, so Termux can start a shell while SELinux is enforcing.
#
# Symptom: every session ends with
#   exec(/data/data/com.termux/files/usr/bin/login): Permission denied
#
# Cause: files in the prefix were left at the level `...:s0` (no categories),
# while the app runs at `...:s0:c137,c257,c512,c768`. Android's MLS rule for
# app data needs the two levels to match, so reading a symlink in the prefix
# (every Termux command is a symlink to coreutils) fails with EACCES, and the
# kernel reports it as "Permission denied" for the script that tried to exec
# it. Files that map to `su`/root (a pkg run, a Nix wrapper, a restorecon pass)
# lose the categories and break the shell again.
#
# The fix relabels the prefix with the context of the app's data directory
# itself, which is the context the app is allowed to use. It is idempotent and
# runs after each update-home.
#
# Usage: bash scripts/fix-termux-labels.sh
# Env:   PREFIX (default /data/data/com.termux/files/usr)

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"

app_ctx="$(su -c "ls -Zd /data/data/com.termux" 2>/dev/null | awk '{print $1}')"
if [ -z "$app_ctx" ]; then
  echo "cannot read the Termux data-dir context (no su?) — skipping" >&2
  exit 0
fi

# Already right? Then leave the files alone: relabelling the whole prefix
# takes a few seconds and touches every inode.
bad="$(su -c "ls -Z '$PREFIX/bin/sh'" 2>/dev/null | awk '{print $1}')"
if [ "$bad" = "$app_ctx" ]; then
  echo "Termux SELinux labels already correct ($app_ctx)."
  exit 0
fi

echo "Relabelling $PREFIX as $app_ctx"
su -c "chcon -R -h '$app_ctx' '$PREFIX'" || {
  echo "!! relabel failed (su denied?)" >&2
  exit 0
}
echo "Done. Termux should start a shell again."
