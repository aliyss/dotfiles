{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  cfg = config.aliyss.profiles;
  standaloneApps = config.aliyss.standaloneApps;
  host = ''$(hostname | sed "s/aliyss-//")'';
  currentHost = builtins.getEnv "HOSTNAME";
  isBlade = lib.hasInfix "blade" currentHost;

  yaml = pkgs.formats.yaml {};

  # App metadata (name, profile, menu entry) lives in one place:
  # flake/lib/apps.nix. This module only decides how it is presented.
  apps = import ../../lib/apps.nix;
  menuApps = filter (app: app ? menu) apps;

  gatedEntry = app: let
    enabled = cfg.${app.profile} || elem app.name standaloneApps;
  in
    {
      key = app.menu.key;
      desc = app.menu.desc + optionalString (!enabled) " (Install)";
    }
    // (
      if enabled
      then {
        cmd = app.menu.cmd;
      }
      else {
        submenu = [
          {
            key = "l";
            desc = "Launch ${app.menu.desc}";
            cmd = app.menu.cmd;
          }
          {
            key = app.menu.key;
            desc = "Enable ${app.menu.desc} only";
            cmd = "foot --title foot_install -e sh -c '$HOME/.config/flake/scripts/update-system -s ${host} -a +${app.name} && echo \"Done — press Enter to close\" && read _'";
          }
          {
            key = "i";
            desc = "Enable ${app.profile} (full suite)";
            cmd = "foot --title foot_install -e sh -c '$HOME/.config/flake/scripts/update-system -s ${host} -p +${app.profile} && echo \"Done — press Enter to close\" && read _'";
          }
        ];
      }
    );

  # Menu placement comes from the registry's menu.group, not from a second
  # hand-maintained list.
  isCreative = app: (app.menu.group or "") == "creative";

  sortedApps = builtins.sort (a: b: a.menu.cmd < b.menu.cmd) menuApps;
  creativeGated = map gatedEntry (filter isCreative sortedApps);
  otherGated = map gatedEntry (filter (app: !(isCreative app)) sortedApps);
  enabledGated = filter (app: app ? cmd) otherGated;
  disabledGated = filter (app: !(app ? cmd)) otherGated;

  brightnessMenu = {
    key = ["l"];
    desc = "Brightness";
    submenu = [
      {
        key = "3";
        desc = "30%";
        cmd = "brightnessctl set 30%";
      }
      {
        key = "4";
        desc = "40%";
        cmd = "brightnessctl set 40%";
      }
      {
        key = "5";
        desc = "50%";
        cmd = "brightnessctl set 50%";
      }
      {
        key = "6";
        desc = "60%";
        cmd = "brightnessctl set 60%";
      }
      {
        key = "7";
        desc = "70%";
        cmd = "brightnessctl set 70%";
      }
      {
        key = "8";
        desc = "80%";
        cmd = "brightnessctl set 80%";
      }
      {
        key = "9";
        desc = "90%";
        cmd = "brightnessctl set 90%";
      }
      {
        key = "0";
        desc = "100%";
        cmd = "brightnessctl set 100%";
      }
      {
        key = "=";
        desc = "+10%";
        cmd = "brightnessctl set +10%";
      }
      {
        key = "-";
        desc = "-10%";
        # Clamp at 50%: read current percent, step down, floor at 50.
        cmd = ''
          sh -c 'p=$(brightnessctl -m | cut -d, -f6 | tr -d "%"); p=''${p%.*}; if [ "$p" -le 60 ]; then brightnessctl set 50%; else brightnessctl set 10%-; fi'
        '';
      }
    ];
  };

  configData = {
    font = "JetBrainsMono Nerd Font 12";
    background = "#282828d0";
    color = "#fbf1c7";
    border = "#8ec07c";
    separator = " ➜ ";
    border_width = 1;
    corner_r = 0;
    padding = 15;
    rows_per_column = 14;
    column_padding = 25;

    anchor = "center";
    margin_right = 0;
    margin_bottom = 0;
    margin_left = 0;
    margin_top = 0;

    inhibit_compositor_keyboard_shortcuts = true;
    auto_kbd_layout = true;

    menu =
      [
        {
          key = "p";
          desc = "Power";
          submenu =
            [
              {
                key = "s";
                desc = "Shutdown";
                cmd = "shutdown -h 0";
              }
              {
                key = "r";
                desc = "Reboot";
                cmd = "reboot";
              }
              {
                key = "l";
                desc = "Lock";
                cmd = "hyprlock";
              }
            ]
            ++ lib.optionals isBlade [
              {
                key = "t";
                desc = "Toggle On/Off";
                cmd = "toggle-laptop-display.sh";
              }
            ];
        }
        # Brightness menu (harmless on desktops; brightnessctl no-ops w/o backlight).
      ]
      ++ [brightnessMenu]
      ++ [
        {
          key = "s";
          desc = "System";
          submenu = let
            profileEntries =
              map (p: let
                toggle =
                  if cfg.${p.name}
                  then "-"
                  else "+";
                toggleDesc =
                  if cfg.${p.name}
                  then "Disable"
                  else "Enable";
              in {
                key = p.key;
                desc = "${toggleDesc} ${p.desc}";
                cmd = "foot --title foot_install -e sh -c '$HOME/.config/flake/scripts/update-system -s ${host} -p ${toggle}${p.name} && echo \"Done — press Enter to close\" && read _'";
              }) [
                {
                  key = "l";
                  name = "llm";
                  desc = "LLM Tools";
                }
                {
                  key = "c";
                  name = "creative";
                  desc = "Creative Apps";
                }
                {
                  key = "g";
                  name = "gaming";
                  desc = "Gaming";
                }
                {
                  key = "a";
                  name = "audio";
                  desc = "Audio Tools";
                }
              ];
            appEntries =
              imap0 (i: app: {
                key = toString (i + 1);
                desc = "Remove ${app}";
                cmd = "foot --title foot_install -e sh -c '$HOME/.config/flake/scripts/update-system -s ${host} -a -${app} && echo \"Done — press Enter to close\" && read _'";
              })
              standaloneApps;
          in
            profileEntries
            ++ optionals (standaloneApps != []) [
              {
                key = "r";
                desc = "Remove standalone apps";
                submenu = appEntries;
              }
            ];
        }
        {
          key = ["e"];
          desc = "Open Applications";
          submenu = let
            alwaysApps = [
              {
                key = "t";
                desc = "Terminal";
                cmd = "herdr-launch Terminal";
              }
              {
                key = "c";
                desc = "Browser";
                cmd = "firefox";
              }
              {
                key = "e";
                desc = "Neovim Screen";
                cmd = "herdr-launch Neovim";
              }
              {
                key = "y";
                desc = "Youtube Music";
                cmd = "pear-desktop";
              }
              {
                key = "m";
                desc = "Stremio";
                cmd = "stremio-linux-shell";
              }
              {
                key = "r";
                desc = "Readest (Ebooks)";
                cmd = "readest";
              }
              {
                key = "g";
                desc = "Gaming Mode";
                # Toggles keyd via gaming.sh. Run it in a foot window so a sudo
                # prompt is answerable; the window closes on success and stays
                # open on failure. `herdr-launch Gaming` only created an empty
                # herdr workspace and never ran the script.
                cmd = "foot --title 'Gaming Mode' -e sh -c '$HOME/.config/hypr/scripts/gaming.sh || { echo \"Gaming mode toggle failed\"; read _; }'";
              }
              {
                key = ["w"];
                desc = "Open Work Applications";
                submenu = [
                  {
                    key = "t";
                    desc = "Microsoft Teams";
                    cmd = "teams-for-linux";
                  }
                  {
                    key = "s";
                    desc = "Slack";
                    cmd = "slack";
                  }
                  {
                    key = "r";
                    desc = "RustDesk";
                    cmd = "rustdesk";
                  }
                ];
              }
              {
                key = "p";
                desc = "Photography";
                # Raw converters from the creative profile (packages.nix), plus
                # Lightroom Classic from the LinDobe Flatpak.
                submenu = [
                  {
                    key = "l";
                    desc = "Lightroom Classic (LinDobe)";
                    cmd = "flatpak run --command=sh --unset-env=WINEPREFIX io.github.le_birnes.AdobeWine -c '/app/adobewine/bin/adobewine lightroomclassic'";
                  }
                  {
                    key = "d";
                    desc = "darktable";
                    cmd = "darktable";
                  }
                  {
                    key = "r";
                    desc = "RawTherapee";
                    cmd = "rawtherapee";
                  }
                  {
                    key = "a";
                    desc = "ART";
                    cmd = "ART";
                  }
                ];
              }
              {
                key = "a";
                desc = "Creative";
                submenu = creativeGated ++ [
                  {
                    # LinDobe Flatpak, not part of the Nix creative profile, so
                    # it is always listed instead of going through gatedEntry.
                    key = "i";
                    desc = "InDesign 2027 (LinDobe)";
                    cmd = "flatpak run --command=sh --unset-env=WINEPREFIX io.github.le_birnes.AdobeWine -c '/app/adobewine/bin/adobewine indesign'";
                  }
                  {
                    key = "l";
                    desc = "Illustrator (LinDobe)";
                    cmd = "flatpak run --command=sh --unset-env=WINEPREFIX io.github.le_birnes.AdobeWine -c '/app/adobewine/bin/adobewine illustrator'";
                  }
                ];
              }
              {
                key = "f";
                desc = "Typography";
                submenu = [
                  {
                    key = "f";
                    desc = "FontForge";
                    cmd = "fontforge";
                  }
                ];
              }
            ];
            allEnabled = builtins.sort (a: b: (a.cmd or "") < (b.cmd or "")) (alwaysApps ++ enabledGated);
          in
            allEnabled
            ++ optionals (disabledGated != []) [
              {
                key = "i";
                desc = "Install apps";
                submenu = disabledGated;
              }
            ];
        }
        {
          key = ["v"];
          desc = "VPN";
          submenu = [
            {
              key = "t";
              desc = "Toggle Tailscale";
              # Toggle the tailnet via a sudo foot prompt (no polkit agent on
              # Hyprland, so use sudo with a TTY). Stopping tailscaled fully
              # disconnects + parks the daemon (battery); starting it brings the node
              # back with `tailscale up`. Notifications are keyed off the actual
              # command exit status, not notify-send's own return value.
              cmd = ''
                foot --title 'Tailscale toggle' -e sh -c '
                  if sudo systemctl is-active --quiet tailscaled && sudo tailscale status >/dev/null 2>&1; then
                    sudo systemctl stop tailscaled && notify-send "Tailscale" "VPN disconnected" || notify-send -u critical "Tailscale" "Failed to stop daemon"
                  else
                    sudo systemctl start tailscaled && sudo tailscale up && notify-send "Tailscale" "VPN connected" || notify-send -u critical "Tailscale" "Failed to bring up Tailscale"
                  fi
                '
              '';
            }
            {
              key = "l";
              desc = "Launch VPN";
              cmd = "foot --title 'VPN Launcher' vpn-launch";
            }
            {
              key = "k";
              desc = "Kill all VPNs";
              cmd = "foot --title 'VPN Kill' sh -c 'sudo pkill -f openvpn && ${pkgs.libnotify}/bin/notify-send \"VPN\" \"All VPN connections closed\"'";
            }
          ];
        }
        {
          key = ["r"];
          desc = "Remote Desktop";
          cmd = "foot --title 'RDP Launcher' rdp-launch";
        }
      ];
  };
in {
  home.file.".config/wlr-which-key/config.yaml".source = yaml.generate "wlr-which-key-config.yaml" configData;
}
