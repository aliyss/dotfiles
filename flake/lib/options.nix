{ lib, ... }: {
  # The `aliyss` option namespace, shared by the NixOS modules and the Home
  # Manager modules (both import this file), so the two systems cannot drift
  # again. Options that only one side uses are still declared here: a NixOS
  # module may read `aliyss.isPhone`, a Home Manager module may read
  # `aliyss.profiles`, and neither has to redeclare the rest.
  options.aliyss = {
    isPhone = lib.mkEnableOption ''
      Termux phone target (Android, Nix via chroot). Gate for phone-specific
      behavior: real-file configs (native Termux can't see the Nix store),
      Tailscale/sshd handling, no Hyprland.
    '';

    profiles = {
      llm = lib.mkEnableOption "LLM tools (ollama, llama-cpp, neo4j)";
      creative = lib.mkEnableOption "Creative apps (Affinity, Blender, DaVinci Resolve)";
      gaming = lib.mkEnableOption "Gaming (Steam, Heroic, Lutris, Bottles, Minecraft)";
      audio = lib.mkEnableOption "Audio tools (Carla, VMPK, vocoder)";
    };

    standaloneApps = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Apps installed individually without enabling the full profile";
    };

    adobeFonts = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable Adobe Fonts (Typekit) Auto Pro extractor – installs via fontconfig and syncs to the Wine prefixes";
      };
      kitId = lib.mkOption {
        type = lib.types.str;
        default = "whl2slc";
        description = "Adobe Fonts kit ID from https://use.typekit.net/<kitId>.css";
      };
    };

    tailscaleSocks5Port = lib.mkOption {
      type = lib.types.str;
      default = "23008";
      description = ''
        Port of the phone's tailscaled SOCKS5 proxy (userspace-networking
        mode), set by apps/tailscale.nix on the daemon's --socks5-server flag.
      '';
    };
  };
}
