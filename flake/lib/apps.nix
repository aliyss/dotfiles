# Single source of truth for the gated applications.
#
# Adding an app is one entry here plus its install line in
# home-manager/packages.nix:
#
#   name    - the standaloneApps key (`update-system -a +<name>`)
#   profile - the `aliyss.profiles.*` option that installs it
#   menu    - wlr-which-key entry; omit for apps that are not in the menu
#             (darktable, rawtherapee, ART, FontForge, ...)
#     key      - the key inside the Open Applications menu
#     desc     - the description shown there
#     cmd      - what it launches
#     group    - "creative" puts it in the Creative submenu; omit for a
#                top-level entry (OBS, Heroic, Steam)
#
# home-manager/packages.nix derives its profile gating from `profile`, and
# home-manager/apps/wlr-which-key.nix builds both the app list and the Creative
# submenu from `profile` + `menu`, so the two can no longer disagree about
# which apps exist or where they live.
[
  {
    name = "affinity";
    profile = "creative";
    menu = {
      key = "a";
      desc = "Affinity V3";
      cmd = "affinity-v3";
      group = "creative";
    };
  }
  {
    name = "anicraft";
    profile = "creative";
    menu = {
      key = "n";
      desc = "AniCraft (Animation)";
      cmd = "anicraft";
      group = "creative";
    };
  }
  {
    name = "art";
    profile = "creative";
  }
  {
    name = "blender";
    profile = "creative";
    menu = {
      key = "b";
      desc = "Blender";
      cmd = "blender";
      group = "creative";
    };
  }
  {
    name = "darktable";
    profile = "creative";
  }
  # DaVinci Resolve disabled for now (slow 3.8 GB download). Restore this
  # entry and the install line in home-manager/packages.nix to bring it back.
  # {
  #   name = "davinci";
  #   profile = "creative";
  #   menu = {
  #     key = "d";
  #     desc = "DaVinci Resolve";
  #     cmd = "davinci-resolve";
  #     group = "creative";
  #   };
  # }
  {
    name = "designcraft";
    profile = "creative";
    menu = {
      key = "s";
      desc = "DesignCraft (Page Layout)";
      cmd = "designcraft";
      group = "creative";
    };
  }
  {
    name = "effectcraft";
    profile = "creative";
    menu = {
      key = "c";
      desc = "EffectCraft (VFX)";
      cmd = "effectcraft";
      group = "creative";
    };
  }
  {
    name = "fontforge";
    profile = "creative";
  }
  {
    name = "heroic";
    profile = "gaming";
    menu = {
      key = "h";
      desc = "Heroic";
      cmd = "heroic";
    };
  }
  {
    name = "obs";
    profile = "creative";
    menu = {
      key = "o";
      desc = "OBS";
      cmd = "obs";
    };
  }
  {
    name = "rawtherapee";
    profile = "creative";
  }
  {
    name = "steam";
    profile = "gaming";
    menu = {
      key = "s";
      desc = "Steam";
      cmd = "steam";
    };
  }
]
