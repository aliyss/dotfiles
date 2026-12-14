# aliyss' dotfiles

My personal NixOS + Home Manager configuration, plus the hand-managed app configs
(Hyprland, foot, Neovim, Firefox/Tridactyl, ...) that live next to it.
Constant work in progress, stuck in that beautiful "configuration hell" we all
know and love.

The repo **is** `~/.config`, and the flake is the `flake/` subdirectory.

---

## Table of Contents

- [Layout](#layout)
- [Installation](#installation)
- [Machines](#machines)
- [Flake structure](#flake-structure)
- [Profiles and standalone apps](#profiles-and-standalone-apps)
- [Adobe apps](#adobe-apps)
- [Fonts](#fonts)
- [Per-site secrets and `.env` files](#per-site-secrets-and-env-files)
- [Command-line helpers](#command-line-helpers)
- [Theming](#theming)
- [Desktop](#desktop)
- [Phone](#phone)
- [Docs index](#docs-index)

---

## Layout

```
~/.config
├── flake/                  # the flake: NixOS + Home Manager configuration
│   ├── flake.nix           # inputs, nixosConfigurations, homeConfigurations
│   ├── modules/            # NixOS-side modules (core, hardware, services, profiles)
│   ├── home-manager/       # user-side modules (apps/, profiles/, services/, themes/)
│   ├── hosts/              # per-machine configuration (bequitta, blade, blisspla, termux)
│   ├── lib/                # theme palette, per-tool theme renderers, app registry
│   ├── packages/           # local derivations (fonts, ArtCraft apps, wine helpers, ...)
│   └── scripts/            # host tools (update-system)
├── hypr/  foot/  nvim/  fish/  ...   # hand-managed app configs
├── aliyss-phone/           # bootstrap and update scripts for the Termux phone
└── images/                 # README screenshots
```

## Installation

```bash
# Clone into ~/.config (the repo is ~/.config, not ~/.config/dotfiles)
git clone https://github.com/aliyss/dotfiles temp
mkdir -p ~/.config
mv -v temp/* ~/.config
mv -v temp/.git temp/.gitignore ~/.config/
rm -rf temp
```

First activation (a fresh machine needs the NixOS side first, because it provides
the user, fonts and services; `update-system` does both in the right order):

```bash
sudo nixos-rebuild switch --flake ~/.config/flake#aliyss-blisspla
home-manager switch --flake ~/.config/flake#aliyss
```

Afterwards use the wrapper:

```bash
update-system -s blisspla                 # NixOS + home-manager (--impure, reads the local fonts)
update-system -s blisspla -p +creative    # ... and turn a profile on
update-system -s blisspla -a +heroic      # ... or a single app
home-manager switch --flake ~/.config/flake#aliyss   # home only
```

`update-system` and `update-home` build with `--impure`: `flake/packages/fonts`
and `~/Documents/fonts` are read from disk, so no font is committed and no input
must be re-locked after a face is added (see [Fonts](#fonts)).

## Machines

| Configuration | Host | Notes |
|---|---|---|
| `aliyss-bequitta` | desktop | NVIDIA, gaming, LLM (CUDA), Android/Termux build host |
| `aliyss-blisspla` | laptop | Intel Arc/Meteor Lake, creative profile, TLP (currently disabled), LinDobe Adobe apps |
| `aliyss-blade` | laptop | configuration present, not yet merged/used |
| `aliyss-termux` | Android phone | Home Manager only, aarch64, Nix inside a chroot — see [`aliyss-phone/README.md`](./aliyss-phone/README.md) |

Per-machine state that changes at runtime (enabled profiles, standalone apps)
lives in [`flake/local.nix`](./flake/local.nix), which `update-system` edits.

## Flake structure

- [`flake/flake.nix`](./flake/flake.nix) — inputs, the three NixOS hosts, the two Home Manager users (desktop + phone), and the on-disk font folders.
- [`flake/modules/default.nix`](./flake/modules/default.nix) — the NixOS module list (core, hardware, services, programs, profiles).
- [`flake/home-manager/home.nix`](./flake/home-manager/home.nix) — the user module list; every app is an explicit import under `home-manager/apps/`.
- [`flake/hosts/blisspla/configuration.nix`](./flake/hosts/blisspla/configuration.nix) — a host: hardware, services, and the `mkForce` overrides that adapt the shared defaults.

The NixOS side owns users, system services, fonts, and system packages
(`flake/modules/packages/system.nix`); the Home Manager side owns everything in
`$HOME`, including the creative/gaming/LLM app sets.

## Profiles and standalone apps

`aliyss.profiles.{creative,gaming,audio,llm}` (declared in
[`flake/modules/options.nix`](./flake/modules/options.nix) and
[`flake/home-manager/options.nix`](./flake/home-manager/options.nix)) gate whole
app sets; `aliyss.standaloneApps` enables one app without its profile. The
gating is applied in [`flake/home-manager/packages.nix`](./flake/home-manager/packages.nix)
and drives the "Install" entries in the `wlr-which-key` menu
([`flake/home-manager/apps/wlr-which-key.nix`](./flake/home-manager/apps/wlr-which-key.nix),
`Super` → `e`).

App metadata lives in one registry, [`flake/lib/apps.nix`](./flake/lib/apps.nix):
name, profile and menu entry. `packages.nix` derives the profile gating from it
and `wlr-which-key.nix` builds the app list and Creative submenu from it, so a
new app is one registry entry plus its install line.

## Adobe apps

Adobe ships no Linux build, and the old Nix-managed Creative Cloud/InDesign
prefix is gone. The Adobe apps now run through the **LinDobe Flatpak**
(`io.github.le_birnes.AdobeWine`, patched Wine 11.20) with one shared prefix at
`~/.var/app/io.github.le_birnes.AdobeWine/data/adobewine/prefix`:

```bash
flatpak run --command=sh --unset-env=WINEPREFIX io.github.le_birnes.AdobeWine \
  -c '/app/adobewine/bin/adobewine indesign'        # illustrator, lightroomclassic, ...
```

They are wired into the `wlr-which-key` Creative and Photography submenus
(`e` → `a` → `i`/`l`, `e` → `p` → `l`). The fonts those UIs need are synced into
the LinDobe prefix by `home.activation.linDobeFonts`
([`flake/home-manager/profiles/adobe-fonts.nix`](./flake/home-manager/profiles/adobe-fonts.nix)),
and InDesign's BA14 print script is installed into that prefix's Scripts panel
by the same activation.

## Fonts

Everything font-related is documented in
[`flake/modules/fonts/README.md`](./flake/modules/fonts/README.md): the unified
folder, how the on-disk faces are read, where a face ends up
(system fontconfig, `~/.fonts`, Wine prefixes), and the naming rules for
matching what documents ask for.

The Adobe Fonts kit and the Auto Pro retagging pipeline are described in
[`flake/packages/adobe-fonts/README.md`](./flake/packages/adobe-fonts/README.md).
## Per-site secrets and `.env` files

Nothing site-specific is tracked. Each interactive helper reads its site config
from a `.env` under `~/Documents`, outside the repo:

| Helper | Config |
|---|---|
| `smb` / `smb-share` | `~/Documents/smb/<site>/.env` (`SMB_SERVER`, `SMB_SHARE`, `SMB_USER`, `SMB_DOMAIN`, `SMB_REALM`, `SMB_KERBEROS`, `SMB_CIFS`, `SMB_CIFS_CREDS`, ...) |
| `vpn-launch` | `~/Documents/vpn/<name>/.env` (`TYPE=openfortivpn\|cisco\|nm`, `GATEWAY`, `PORT`, `USERNAME`, `PASSWORD`, `REALM`, `LOGIN_TYPE`, `RBW_VPN_CONFIG`, ...) |
| `printer-setup` | `~/Documents/printers/<site>/.env` (`PRINTER_SERVER`, `PRINTER_SHARE`, `PRINTER_DESC`) |
| `ssh-launch` | `~/Documents/ssh/<name>.env` |
| `rdp-launch` | rbw entry named by `RBW_RDP_CONFIG`; optional `.env` for `VPN_CONFIG` |

Prefer **rbw** for passwords (`RBW_VPN_CONFIG`, `RBW_SSH_CONFIG`,
`RBW_RDP_CONFIG`) or let the helper prompt; the printer password is stored only
in root-owned `/etc/cups/printers.conf`. `flake/.env` is ignored by git (`**/.env`) and is merged into
`home.sessionVariables` by `home.nix`; it carries non-secret session values.

## Command-line helpers

Installed by the Home Manager app modules:

| Command | Module |
|---|---|
| `update-system`, `update-home` | `flake/scripts/update-system`, `apps/fish.nix` |
| `smb`, `smb-share` | [`apps/smb.nix`](./flake/home-manager/apps/smb.nix) |
| `vpn-launch`, `fortivpn` | [`apps/vpn.nix`](./flake/home-manager/apps/vpn.nix), [`apps/fortivpn.nix`](./flake/home-manager/apps/fortivpn.nix) |
| `printer-setup` | [`apps/printing.nix`](./flake/home-manager/apps/printing.nix) |
| `ssh-launch` | [`apps/ssh.nix`](./flake/home-manager/apps/ssh.nix) |
| `rdp-launch` | [`apps/rdp.nix`](./flake/home-manager/apps/rdp.nix) |
| `herdr-launch`, `herdr-workspace` | [`apps/herdr.nix`](./flake/home-manager/apps/herdr.nix) |

The printer queue is created by `printer-setup`, which prompts for the password
instead of passing it on a command line and stores it only in CUPS.

## Theming

One palette, one source of truth: [`flake/lib/theme.nix`](./flake/lib/theme.nix).
Every tool theme is generated from it by a renderer in `flake/lib/themes/`
(foot, Neovim, btop, yazi, mako, hyprlock, Firefox, Tridactyl, fzf, herdr,
opencode, pi, YouTube Music, Termux) and wired up in
[`flake/home-manager/themes/default.nix`](./flake/home-manager/themes/default.nix).
Change a token in `theme.nix`, rebuild, and every app follows.

## Desktop

- **Hyprland** — hand-managed in [`hypr/hyprland.lua`](./hypr/hyprland.lua) +
  `hypr/hyprland_source.lua`, which Home Manager's Hyprland module pulls in via
  `require("hyprland_source")`
  ([`flake/home-manager/home.nix`](./flake/home-manager/home.nix)).
  Extra packages and portal/keyring services come from `flake/modules/programs/`
  and `flake/modules/services/`.
- **foot** — [`foot/foot.ini`](./foot/foot.ini).
- **Shell** — fish, generated in [`apps/fish.nix`](./flake/home-manager/apps/fish.nix).
- **Neovim** — [`apps/neovim.nix`](./flake/home-manager/apps/neovim.nix) with the
  plugin set in `apps/neovim-plugins.nix`. If Semshi complains:
  `:UpdateRemotePlugins`.
- **Herdr** — [`apps/herdr.nix`](./flake/home-manager/apps/herdr.nix); it is the
  workspace manager every pane and SSH session starts in (`herdr-workspace main`).
- **Firefox / Tridactyl** — [`apps/firefox.nix`](./flake/home-manager/apps/firefox.nix);
  theme install: `:colourscheme --url https://raw.githubusercontent.com/aliyss/dotfiles/master/tridactyl/themes/aliyss.css aliyss`.
- **Keyboard layout** — custom `ga`, Colemak-DHM based with Swiss special
  characters: [`xkb/symbols/ga`](./xkb/symbols/ga).
- **Spotify** — Spicetify was dropped in the dead-module cleanup; the stock
  client is used. Screenshot: [`images/spotify.png`](./images/spotify.png).

Screenshots: [`images/zsh.png`](./images/zsh.png),
[`images/spotify.png`](./images/spotify.png),
[`images/tridactyl.png`](./images/tridactyl.png).

## Phone

The Termux phone is a first-class Home Manager target (`aliyss-termux`) with its
own bootstrap, chroot, wrapper and Tailscale handling. Start at
[`aliyss-phone/README.md`](./aliyss-phone/README.md).

## Docs index

- [`flake/modules/fonts/README.md`](./flake/modules/fonts/README.md) — fonts, Wine font sync, naming rules.
- [`flake/packages/adobe-fonts/README.md`](./flake/packages/adobe-fonts/README.md) — Adobe Fonts kit, Auto Pro retagging.
- [`flake/docs/color-management-linux.md`](./flake/docs/color-management-linux.md) — ICC profiles and the HGK PDF/X workflow.
- [`aliyss-phone/README.md`](./aliyss-phone/README.md) — phone bootstrap, updates, Android app installs.

## Known rough edges

Tracked here so they don't get lost; none of them affect a running system.

- The Adobe apps (LinDobe Flatpak) are outside Nix; their fonts and InDesign
  print script are re-applied by the `linDobeFonts` activation, so a prefix
  reset loses them until the next `home-manager switch`.
- `hosts/blade` exists but is not used yet.
- `barracudavpn` needs its vendor `.deb` downloaded next to `barracuda.nix`
  (gitignored); it is not fetchable without the portal login.
