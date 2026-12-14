# Phone Management (aliyss-phone)

This folder contains documentation and scripts for managing the Android (Termux)
phone as a **managed device of the dotfiles flake** — same central theme
(`flake/lib/theme.nix`) as the desktop, applied declaratively via home-manager
(which runs inside the existing Termux app through a kernel `chroot`).

## How it works

- The phone is registered in `flake/flake.nix` as
  `homeConfigurations.aliyss-termux` (`flake/hosts/termux/home.nix`, aarch64).
- That config shares the same theme and app modules as the desktop
  (`flake/home-manager/themes/default.nix`, `apps/fish.nix`, `apps/herdr.nix`),
  with `aliyss.isPhone = true` gating the phone-specific bits: real-file
  configs written directly on the phone (`~/.termux/colors.properties`,
  `~/.config/fish/config.fish`, `~/.hushlogin`), Tailscale/sshd handling,
  and no Hyprland.
- Nix itself runs natively inside a kernel `chroot` (the phone's `/` is
  dm-verity read-only, so a real `/nix` mountpoint is impossible). The store
  lives at `~/.nix/nix` and is bind-mounted at `/nix` inside the chroot; this
  needs root (KernelSU/Magisk) for the bind mounts + chroot.
- Every tool installed via `home.packages` is automatically wrapped into
  `~/.local/bin` (`ensure-nix-wrappers.sh`, run by `update-home.sh` after each
  switch), so `bat`, `eza`, `fd`, `jq`, `rg`, `btop`, `nix` and `home-manager`
  all work from a normal Termux shell (fish or bash) — the wrapper transparently
  runs the glibc binary inside the chroot.

## Fresh phone (bootstrap)

On a fresh Termux, **one command** sets everything up:

```bash
curl -fsSL https://raw.githubusercontent.com/aliyss/dotfiles/master/aliyss-phone/nix-install.sh | bash
```

`nix-install.sh` does all of it:

- installs prerequisites (`git`, `fish`, `openssh`, `termux-api`),
- checks for root (`su`) and copies busybox (needed for the chroot's
  mount/unshare/setuidgid),
- sets fish as the default shell (`~/.termux/shell`),
- starts `sshd` and (optionally) writes `~/.ssh/authorized_keys` from
  `SSH_AUTHORIZED_KEYS`,
- (Tailscale is NOT installed here — the flake builds the patched binaries
  and owns the runit service; see the Tailscale section below),
- builds the chroot Nix environment (bind-mounts `~/.nix/nix` at `/nix` inside
  the rootfs), installs Nix (single-user) + home-manager,
- installs PATH wrappers so `nix`, `home-manager` and every `home.packages`
  tool work from a plain Termux shell (fish or bash),
- clones/merges this repo into `~/.config` (the dotfiles convention — the repo
  IS `~/.config`, flake at `~/.config/flake`) and applies the phone config
  (theme, tools, aliases, opencode theme, `.hushlogin`).

The only manual step after the command: authorize the phone on your tailnet —
`tailscale up` (opens/prints an auth URL; one-time).

> Prerequisite: the repo must already contain `flake/hosts/termux`,
> `flake/home-manager/options.nix`, `flake/home-manager/themes/default.nix`,
> `flake/home-manager/apps/fish.nix` and the `aliyss-phone/` scripts (this
> README) before provisioning a phone.

## Updating the phone

The phone's fish config provides the same commands as the desktop:

```fish
update-system   # Termux base (pkg upgrade) + flake inputs (nix flake update) + home
update-home     # pull repo + rebuild + activate aliyss-termux, reload colors
update-phone    # alias of update-home
upgrade-flake   # nix flake update --flake ~/.config/flake
install-app     # build + pm-install an Android app from aliyss-android-pkgs
uninstall-app   # pm-uninstall an app (dotted or dashed id)
```

## KernelSU sepolicy modules (`aliyss-phone/ksu/`)

A KernelSU module that carries SELinux rules lives in `aliyss-phone/ksu/<id>/`
as two files: `module.prop` and `sepolicy.rule`. `update-home` installs every
one of them into `/data/adb/modules` with
`scripts/install-ksu-sepolicy.sh`; a changed rule prints a reboot hint, because
KernelSU reads `sepolicy.rule` only at boot.

The rules cannot be plain Nix files in the store: KernelSU loads them at boot,
outside the chroot, where `/nix` does not exist. Keeping them in the repo makes
them versioned and re-applied on every switch, and the install script is the
one place that talks to `/data/adb`.

### Current module: `termux-exec-fix`

Symptom: Termux opens but every session ends with
`exec(/data/data/com.termux/files/usr/bin/login): Permission denied`.

What was measured on 2026-12-15 (phone A059, Android 15):

- `setenforce 0` makes Termux start normally; `setenforce 1` breaks it again.
- No `execute` denial appears in `dmesg`, so the ROM denies it with a
  `dontaudit` rule.
- The same happens to any exec of a file in the app's data dir, so the shell
  cannot start at all.

The module allows `untrusted_app_27` (Termux targets SDK 28) to execute files
and read symlinks in `app_data_file`. **Status: not confirmed yet.** The rules
were installed and the phone rebooted twice; Termux still fails while SELinux
is enforcing. Two other causes are still open:

- SukiSU/SUSFS path hiding in the KernelSU manager can deny paths to apps
  without an SELinux log. Check the manager's hide list for `/data/data`.
- A `neverallow` in this ROM's policy removes the allowed rule even when it is
  written; KernelSU then skips it.

If neither is the cause, the workaround is to keep using SSH (over adb or
Tailscale) for the phone, which is not affected.

## Installing Android apps (aliyss-android-pkgs)

The flake inputs [aliyss/aliyss-android-pkgs](https://github.com/aliyss/aliyss-android-pkgs)
and re-exports its package set (`flake/flake.nix`), so every pinned app-id can
be built straight from the dotfiles flake on the phone. **The install engine
lives in the android-pkgs repo itself** — `scripts/install.sh`, packaged as
`.#android-install` (also added to `home.packages` on the phone, so the
commands below are plain aliases to it). There is no per-user install script.

`install-app` builds the app (`nix build <flake>#<app-id>`, dotted or dashed
id accepted) and `pm install -r`s it as root (`su`), mapping the chroot store
path to the host-visible `~/.nix/nix/store` (since `/nix` only exists inside
the chroot); `uninstall-app` is the inverse:

```fish
install-app com.darkempire78.opencalculator   # one app
install-app org.videolan.vlc com.spotify.music # several at once
uninstall-app com.darkempire78.opencalculator
```

The APKs are the pinned, hash-verified artifacts from aliyss-android-pkgs
(F-Droid / IzzyOnDroid / APKPure sources, see that repo's trust model).
`pm install` runs with a 60s poll: if **Google Play Protect** blocks the app
(older/flagged APKs show an "Unsafe app blocked" dialog on the phone), the
installer reports it and exits — allow the app in Play Protect on the phone
(or pick another) and re-run.

### Declarative installs (`aliyss.androidPkgs`)

Apps are **declared in the home-manager config** —
`flake/hosts/termux/home.nix`. The module behind the option ships with
aliyss-android-pkgs (`homeManagerModules.<system>.default`), so the
install logic lives in that repo:

```nix
aliyss.androidPkgs = {
  enable = true;
  apps = [
    "com.darkempire78.opencalculator"
    "org.videolan.vlc"
  ];
};
```

Every `update-home` (home-manager switch) runs the repo installer in
on-device mode for the declared apps (APK staged under `$HOME`, root
`pm install -r`, bounded 60s Play Protect poll). A blocked/failed app fails
the switch loudly — allow it in Play Protect (or remove the id) and re-run.
**Removing an app-id uninstalls it**: the previous declaration is tracked in
`~/.local/state/aliyss-android-pkgs`, and apps that disappeared from the list
are `pm uninstall`ed on the next switch (best-effort — failures only warn).

Or, to only re-apply without pulling: `PULL=0 ~/.config/aliyss-phone/update-home.sh`.
The scripts live in `aliyss-phone/` (`update-home.sh`, `update-system.sh`,
`ensure-nix-wrappers.sh`); `update-phone.sh` is kept as a compat wrapper for
`update-home.sh`.

> The Nix binary itself is version-pinned by `nix-install.sh` (`NIX_VERSION`);
> bump it there to update Nix (`nix upgrade-nix` is unavailable because the
> profile is managed by `nix profile`).

## Manual setup — now handled by nix-install.sh

The steps that used to be manual are automated: `pkg install openssh fish
termux-api`, fish as default shell, sshd. Tailscale is fully declarative now
(flake-owned binaries + service, see below). The only remaining manual bits:
- `tailscale up` (one-time device authorization on your tailnet), and
- optionally pass `SSH_AUTHORIZED_KEYS='ssh-ed25519 AAAA...'` to
  `nix-install.sh` to add your desktop's key (default: no key is added).

## Android settings + hooks (aliyss-android-settings)

A sibling repo to android-pkgs, [aliyss/aliyss-android-settings](https://github.com/aliyss/aliyss-android-settings)
(currently consumed as a **local path** on the phone:
`~/Projects/aliyss-android-settings`), provides declarative Android settings
and hook services via `aliyss.androidSettings` in
`flake/hosts/termux/home.nix` (module: `apps/android-settings.nix`):

```nix
aliyss.androidSettings = {
  enable = true;
  props = {                                   # `settings put` on every switch
    "global.window_animation_scale" = "0.75";
  };
  hooks = [ "battery-low" "night-dnd" "night-dark" ];   # runit services
  hookConfig."battery-low".THRESHOLD = "10"; # per-hook env overrides
};
```

The engine (`android-settings` CLI, also wrapped into `~/.local/bin`) applies
props idempotently and manages one termux-services (runit) service per hook
(`android-settings-<hook>`, autostarting at Termux boot). Hooks removed from
the list are uninstalled on the next switch (state:
`~/.local/state/aliyss-android-settings/hooks`); hook logs land in
`~/.local/state/aliyss-android-settings/logs/`. Authoring new hooks: see the
repo's README.

The engine is consumed as the `aliyss-android-settings` flake input (pinned in
`flake.lock`), exactly like `aliyss-android-pkgs` — no `--impure` switch needed.

## Wi-Fi proxy (`scripts/wifi-proxy.sh`)

Set or clear the phone's HTTP proxy from the shell —
`~/.config/aliyss-phone/scripts/wifi-proxy.sh` (needs root, uses KernelSU's
`su` like `clear-homeless-shelter.sh`):

```sh
wifi-proxy.sh on 10.0.0.5:8080                        # host:port (port only => 127.0.0.1)
wifi-proxy.sh on 10.0.0.5:8080 localhost,127.0.0.1   # + optional exclusion list
wifi-proxy.sh status                                  # what is set
wifi-proxy.sh off                                     # clear (`http_proxy :0`, not `delete`)
```

It writes `Settings.Global.http_proxy`, the value ConnectivityService uses for
every network that has no proxy of its own — so it covers the Wi-Fi the phone is
on (and mobile data). The **per-network** proxy in the Wi-Fi network's own
settings is a different value, kept in `WifiConfigStore.xml`, and cannot be
written from a shell — use the Settings UI when you need per-network scope.
Whether an app honours the system proxy is up to the app.

A proxy that should always be on is better declared in
the `aliyss.androidSettings.props` block above (re-applied on every switch):

```nix
aliyss.androidSettings.props."global.http_proxy" = "10.0.0.5:8080";
```

## SSH Shortcuts

The phone is accessible via Tailscale at:

- **Hostname**: `aliyss-termux` (or use the IP directly)
- **Port**: `8022`
- **User**: `aliyss`

## Tailscale (declarative, flake-managed)

Tailscale is fully owned by home-manager — the bropines `.deb` / `curl|bash`
installer is gone:

- The patched binaries (`tailscale` + `tailscaled`) are built from source by the
  flake (`flake/packages/tailscale-termux`; upstream bropines patches vendored
  in `flake/packages/tailscale-termux/patches/`) and wrapped into
  `~/.local/bin` like every other nix tool on the phone.
- The runit service (`$PREFIX/var/service/tailscaled/run`) is written by
  `home.activation` and auto-starts at Termux boot via termux-services — the
  same supervision `sshd` gets. A plain `update-home` re-applies it and
  restarts the daemon when the config changes.
- The daemon runs in userspace-networking mode (no `/dev/net/tun`, no root)
  and serves a SOCKS5 proxy on `aliyss.tailscaleSocks5Port` (default `23008`).

Commands:

- `tailscale up` — one-time device authorization on your tailnet (prints an auth URL).
- `tailscale status` / `tailscale ping <host>` — check connectivity.
- `tailscale down` / `tailscale up` — stop/resume the daemon.
- `SVDIR=$PREFIX/var/service sv restart tailscaled` — control the runit
  service directly (plain `sv` can't find the service dir on this phone; the
  daemon runs as a static binary in the app domain, so runit fully controls
  it).

> `tailscale ssh` is not available on the phone: tailscale's built-in SSH does
> not compile for `GOOS=android`, so the daemon is built with `ts_omit_ssh`
> (same limitation as the old `.deb`).

### Troubleshooting

- **Daemon restart drops the phone from the tailnet.** Recovery is on-device:
  `SVDIR=$PREFIX/var/service sv restart tailscaled` (or `pkill -f tailscaled`
  — note pgrep's `-x` flag is broken in this procps build). If that's not
  enough, `su -c 'pkill -9 -f tailscaled'` (a wedged `runsv` may need
  `su -c 'kill -9 <pid>'` — runsvdir respawns it cleanly).
- **Migrating from the old bropines `.deb`:** `dpkg -r tailscale-termux` leaves
  a stale `$PREFIX/var/service/tailscaled/log/` dir whose `run` script is gone;
  runit wedges its runsv on that. The activation removes it automatically, but
  if runsv is wedged from a previous state, delete the dir manually
  (`rm -rf $PREFIX/var/service/tailscaled/log`).

## Generated files

Everything the old `sync-phone.sh` pushed over scp is now written by
home-manager on the phone:

- `~/.termux/colors.properties` — Termux colors
- `~/.config/fish/config.fish` — fish config
- `~/.hushlogin` — suppress the Termux login banner
- `$PREFIX/var/service/tailscaled/run` — the tailscaled runit service (see
  the Tailscale section)
- plus `home.packages` (bat, btop, eza, fd, jq, ripgrep, tailscale-termux,
  zoxide)

These are written as **real files** on the phone (home-manager's `home.file`
links them into the store, but the phone's `/nix` is invisible to native Termux
apps — an activation step copies them out). **Do not edit them directly.**
Modify `flake/lib/theme.nix`, `flake/lib/themes/termux.nix` (colors) or
`flake/home-manager/apps/fish.nix` (fish) — under the `isPhone` branches — then
run `update-home`.

The phone's opencode also gets the generated `catppuccin` theme
(`.config/opencode/themes/catppuccin.json`). The theme is selected via the
tracked `opencode/tui.json` (`"theme": "catppuccin"`), the same as on the
desktop; `opencode.jsonc` stays the tracked repo file.

> `scripts/sync-phone.sh` and the desktop's scp copies are **retired** — the
> phone updates itself from the flake. The repo's `aliyss-phone/scripts/`
> directory can be removed.
