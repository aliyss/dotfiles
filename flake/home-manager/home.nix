{
  pkgs,
  config,
  lib,
  hyprland,
  hyprland-plugins,
  hyprland-dynamic-cursors,
  hyprland-hyprspace,
  tidalcycles-nix,
  ...
}: let
  # Default session variables
  defaultSessionVars = {
    # Emacs
    LSP_USE_PLISTS = "true";
    # Firefox
    MOZ_ENABLE_WAYLAND = "1";
    # Wine
    WINEPREFIX = "${config.home.homeDirectory}/.wine/";
    EDITOR = "nvim";
  };

  # Read the .env file safely
  envFile = ../.env;
  envFileContent =
    if builtins.pathExists envFile
    then builtins.readFile envFile
    else "";
  envVars = builtins.foldl' (
    acc: line: let
      parts = lib.splitString "=" line;
    in
      if builtins.length parts == 2
      then acc // {"${(builtins.elemAt parts 0)}" = "${(builtins.elemAt parts 1)}";}
      else acc
  ) {} (lib.splitString "\n" envFileContent);
in {
  imports = [
    ./options.nix
    ./themes/default.nix
    ./fonts.nix
    # tidalcycles-nix still reads the platform flags through
    # `pkgs.stdenv.isDarwin` / `isLinux`, which nixpkgs marks deprecated, so
    # every evaluation prints four warnings. Hand the module a pkgs whose stdenv
    # answers those two names from hostPlatform: same values, no warnings. The
    # rest of the tree keeps the untouched stdenv.
    (args: (import "${tidalcycles-nix}/modules/home-manager/tidalcycles.nix") (args
      // {
        pkgs = pkgs // {
          stdenv = pkgs.stdenv // {
            inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
          };
        };
      }))
    ./packages.nix

    ./apps/wayland.nix
    ./apps/herdr.nix
    ./apps/wlr-which-key.nix
    ./apps/vpn.nix
    ./apps/fortivpn.nix
    ./apps/fortivpn-import.nix
    ./apps/rdp.nix
    ./apps/printing.nix
    ./apps/smb.nix
    ./apps/ssh.nix
    ./apps/yazi.nix
    ./apps/fish.nix
    ./apps/btop.nix
    ./apps/bat.nix
    ./apps/zen-proxy.nix
    ./apps/pi.nix
    ./apps/local-llm.nix
    ./apps/cloud-llm.nix
    ./apps/hyprlock.nix
    ./apps/direnv.nix
    ./apps/foot/default.nix
    ./apps/neovim.nix
    ./apps/firefox.nix
    ./apps/youtube-music.nix
    ./apps/tidalcycles.nix
    ./apps/affinity-ai.nix

    ./services/mako.nix
    ./services/activity-watcher.nix
    ./services/clipse.nix
    ./services/hypridle.nix

    ./profiles/creative.nix
    ./profiles/adobe-fonts.nix

    ../local.nix
  ];

  # Home Manager needs a bit of information about you and the paths it should manage.
  home.username = "aliyss";
  home.homeDirectory = "/home/aliyss";

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  #
  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "23.05"; # Please read the comment before changing.

  home.file = {};

  home.sessionVariables =
    lib.attrsets.recursiveUpdate defaultSessionVars envVars
    // {
      XKB_CONFIG_EXTRA_PATH = "${config.home.homeDirectory}/.config/xkb";
    };

  # Native UI font. Segoe UI comes from the Adobe Fonts kit
  # (packages/adobe-fonts -> modules/fonts/default.nix -> fontconfig); the Wine
  # side of the same 12 faces is registered into the prefixes by
  # profiles/adobe-fonts.nix. Setting it here stops GTK apps falling back to
  # Noto Sans while Affinity renders in Segoe UI.
  # dconf is the least invasive lever: enabling the `gtk` module would also
  # rewrite the theme and icon names into gtk-3.0/settings.ini.
  # The family only resolves once the *system* fontconfig carries the current
  # adobe-fonts output (nixos-rebuild switch) - until then GTK silently falls
  # back exactly as it does today.
  dconf.settings."org/gnome/desktop/interface" = {
    font-name = "Segoe UI 11";
  };

  home.pointerCursor = {
    enable = true;
    package = pkgs.simp1e-cursors;
    name = "Simp1e-Dark";
    size = 28;
    gtk.enable = true;
    x11.enable = true;
  };

  # Let Home Manager install and manage itself.
  programs.home-manager = {
    enable = true;
  };

  nixpkgs.config.permittedInsecurePackages = [
    "qtwebengine-5.15.19"
  ];

  wayland.windowManager.hyprland = {
    enable = true;
    systemd.enable = true;
    configType = "lua";
    package = hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
    plugins = [
      # hyprland-plugins.packages.${pkgs.stdenv.hostPlatform.system}.hyprexpo
      # hyprland-plugins.packages.${pkgs.stdenv.hostPlatform.system}.hyprscrolling
      # hyprland-dynamic-cursors.packages.${pkgs.stdenv.hostPlatform.system}.hypr-dynamic-cursors
      # hyprland-hyprspace.packages.${pkgs.stdenv.hostPlatform.system}.Hyprspace
    ];
    extraConfig = ''
      require("hyprland_source")
    '';
  };

  nixpkgs.config.allowUnfree = true;
}
