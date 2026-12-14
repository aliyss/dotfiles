{
  config,
  pkgs,
  lib,
  herdr,
  hyprland,
  ...
}:
let
  herdrPkg = herdr.packages.${pkgs.stdenv.hostPlatform.system}.herdr;
  herdrPluginDir = "${config.xdg.configHome}/herdr/plugins/vim-herdr-navigation";
  herdrFreebuffPluginDir = "${config.xdg.configHome}/herdr/plugins/freebuff.integration";

  # Herdr restores every pane's saved cwd from session.json when the server
  # starts. If that cwd is on a network mount whose server is gone (a stale
  # CIFS/NFS automount, a removed USB disk), the restore blocks in
  # uninterruptible kernel I/O — no signal stops it — and the server never
  # answers again: clients connect, draw nothing but a cursor, and stay blank.
  # This rewrites those paths to $HOME before the server starts. It only reads
  # /proc/self/mountinfo, so the check itself can never hang.
  sessionGuardPy = ''
    import json
    import os
    import sys

    # Filesystem types whose reads can block indefinitely when the server that
    # backs them is unreachable.
    UNSAFE = {
        "cifs", "smb3", "smbfs", "nfs", "nfs4", "afs", "9p", "ceph",
        "davfs", "glusterfs", "lustre", "fuse.sshfs", "fuse.rclone",
    }
    KEYS = {"cwd", "identity_cwd"}


    def mount_table():
        table = []
        with open(os.environ.get("HERDR_MOUNTINFO", "/proc/self/mountinfo"),
                  "r", errors="replace") as fh:
            for line in fh:
                left, sep, right = line.partition(" - ")
                if not sep:
                    continue
                fields = left.split()
                if len(fields) < 5:
                    continue
                point = fields[4].replace("\\040", " ")
                fstype = right.split()[0] if right.split() else ""
                table.append((point, fstype))
        table.sort(key=lambda item: len(item[0]), reverse=True)
        return table


    def unsafe_reason(path, table):
        if not path.startswith("/"):
            return None
        for point, fstype in table:
            if point == "/" or path == point or path.startswith(point.rstrip("/") + "/"):
                if fstype in UNSAFE:
                    return "on " + fstype + " mount " + point
                if fstype == "autofs":
                    # Not mounted yet: touching it would trigger the (possibly
                    # dead) mount, which is the hang we are here to prevent.
                    return "behind autofs mount " + point
                break
        # Local filesystem — or no mount in this namespace covers the path at
        # all (Termux has no / entry). Either way a directory that is not
        # there cannot be restored into.
        try:
            if not os.path.isdir(path):
                return "missing directory"
        except OSError as exc:
            return "unreadable (" + str(exc.strerror) + ")"
        return None


    def main():
        session = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
            os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")),
            "herdr", "session.json")
        if not os.path.exists(session):
            return 0
        try:
            with open(session, "r", encoding="utf-8") as fh:
                data = json.load(fh)
        except (OSError, ValueError) as exc:
            print("herdr-session-guard: cannot read " + session + ": " + str(exc),
                  file=sys.stderr)
            return 0

        table = mount_table()
        home = os.path.expanduser("~")
        changed = []

        def fix(node):
            if isinstance(node, dict):
                for key, value in node.items():
                    if key in KEYS and isinstance(value, str):
                        reason = unsafe_reason(value, table)
                        if reason:
                            node[key] = home
                            changed.append((value, reason))
                    else:
                        fix(value)
            elif isinstance(node, list):
                for item in node:
                    fix(item)

        fix(data)
        if not changed:
            return 0
        for path, reason in changed:
            print("herdr-session-guard: " + path + " -> " + home + " (" + reason + ")",
                  file=sys.stderr)
        tmp = session + ".tmp." + str(os.getpid())
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=2)
            fh.write("\n")
        os.replace(tmp, session)
        return 0


    if __name__ == "__main__":
        sys.exit(main())
  '';

  # Desktop-only: the guard exists for network mounts, which the phone has none
  # of, and it would pull a ~100 MB python3 into the Termux store for nothing.
  herdrSessionGuard = pkgs.writeShellScriptBin "herdr-session-guard" (
    if config.aliyss.isPhone then
      ''
        # No-op on the phone: panes only ever live under $HOME here, and a
        # network-mount check would cost a python3 in the Termux store.
        exit 0
      ''
    else
      ''
        exec ${pkgs.python3}/bin/python3 ${pkgs.writeText "herdr-session-guard.py" sessionGuardPy} "$@"
      ''
  );

  # Start the server, repairing its saved session first, and replace it if it
  # is already wedged: a stuck server keeps the socket open while never
  # answering, so attaching to it is exactly the blank screen.
  herdrServerUp = pkgs.writeShellScriptBin "herdr-server-up" ''
    set -uo pipefail
    herdr=${herdrPkg}/bin/herdr
    timeout=${pkgs.coreutils}/bin/timeout

    ${herdrSessionGuard}/bin/herdr-session-guard || true

    # Panes inherit the *server's* environment, not the client's. A server that
    # a freshly SSH'd shell starts (every SSH session runs `herdr-workspace`)
    # therefore hands every pane - desktop ones included - a shell with no
    # XDG_RUNTIME_DIR / WAYLAND_DISPLAY / DISPLAY / HYPRLAND_INSTANCE_SIGNATURE:
    # GUI clients die with "Failed to open display" (pavucontrol, anything GTK)
    # and hyprctl, which the intent-router actions shell out to, cannot reach
    # the compositor. Hyprland exports those into the systemd user manager at
    # login, so adopt them from there before starting the server. Whatever the
    # current environment already sets wins.
    graphical_env() {
      command -v systemctl >/dev/null 2>&1 || return 0
      local line key value
      while IFS= read -r line; do
        key=''${line%%=*}
        value=''${line#*=}
        case "$key" in
          XDG_RUNTIME_DIR|WAYLAND_DISPLAY|DISPLAY|HYPRLAND_INSTANCE_SIGNATURE) ;;
          *) continue ;;
        esac
        [ -n "''${!key:-}" ] && continue
        [ -n "$value" ] && export "$key=$value"
      done <<< "$(systemctl --user show-environment 2>/dev/null)"
    }
    graphical_env

    start_server() {
      "$herdr" server >/dev/null 2>&1 &
      tries=0
      while [ "$tries" -lt 30 ]; do
        if "$timeout" 2 "$herdr" workspace list >/dev/null 2>&1; then
          return 0
        fi
        sleep 0.2
        tries=$((tries + 1))
      done
      return 1
    }

    if start_server; then
      exit 0
    fi

    echo "herdr-server-up: server not answering, replacing it" >&2
    ${pkgs.procps}/bin/pkill -9 -f "${herdrPkg}/bin/herdr server" 2>/dev/null || true
    sleep 0.5
    start_server || echo "herdr-server-up: server still not answering" >&2
  '';

  herdrWorkspace = pkgs.writeShellScriptBin "herdr-workspace" ''
    set -euo pipefail
    label="''${1:?usage: herdr-workspace <label>}"

    ${herdrServerUp}/bin/herdr-server-up

    id=$(${pkgs.coreutils}/bin/timeout 10 ${herdrPkg}/bin/herdr workspace list 2>/dev/null | ${pkgs.jq}/bin/jq -r \
      --arg label "$label" \
      '.result.workspaces[] | select(.label == $label) | .workspace_id' 2>/dev/null || :)
    if [ -n "$id" ]; then
      ${pkgs.coreutils}/bin/timeout 10 ${herdrPkg}/bin/herdr workspace focus "$id" 2>/dev/null || true
    else
      ${pkgs.coreutils}/bin/timeout 10 ${herdrPkg}/bin/herdr workspace create --label "$label" --focus 2>/dev/null || true
    fi

    exec ${herdrPkg}/bin/herdr
  '';

  # Desktop-only: relies on Hyprland's hyprctl, which doesn't exist on the
  # Termux phone (aarch64). Gated on aliyss.isPhone.
  herdrLaunch = lib.mkIf (!config.aliyss.isPhone) (
    let
      hyprctl = "${hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland}/bin/hyprctl";
    in
    pkgs.writeShellScriptBin "herdr-launch" ''
        set -euo pipefail
        label="''${1:?usage: herdr-launch <label>}"

        existing=$(${hyprctl} clients -j 2>/dev/null | ${pkgs.jq}/bin/jq -r \
        '.[] | select(.class == "foot" and .title == "herdr") | .address' 2>/dev/null | head -1)

      if [ -n "$existing" ]; then
        target_ws=$(${hyprctl} clients -j 2>/dev/null | ${pkgs.jq}/bin/jq -r \
          --arg addr "$existing" \
          '.[] | select(.address == $addr) | .workspace.id' 2>/dev/null)
        ${hyprctl} dispatch "hl.dsp.focus({workspace=$target_ws})" 2>/dev/null || true
        ${hyprctl} dispatch "hl.dsp.focus({window=\"address:$existing\"})" 2>/dev/null || true

        ${herdrServerUp}/bin/herdr-server-up

        id=$(${pkgs.coreutils}/bin/timeout 10 ${herdrPkg}/bin/herdr workspace list 2>/dev/null | ${pkgs.jq}/bin/jq -r \
          --arg label "$label" \
          '.result.workspaces[] | select(.label == $label) | .workspace_id' 2>/dev/null || :)
        if [ -n "$id" ]; then
          ${herdrPkg}/bin/herdr workspace focus "$id" 2>/dev/null || true
        else
          ${herdrPkg}/bin/herdr workspace create --label "$label" --focus 2>/dev/null || true
        fi

        exit 0
      fi

      exec foot -T "herdr" -e herdr-workspace "$label"
    ''
  );
in
{
  config = {
    home.packages = [
      herdrPkg
      pkgs.jq
      herdrWorkspace
      herdrLaunch
      # Escape hatches: `herdr-session-guard` shows/repairs what herdr would
      # restore, `herdr-server-up` restarts a server that stopped answering.
      herdrServerUp
      herdrSessionGuard
    ];

    # Plugin manifest
    home.file."${herdrPluginDir}/herdr-plugin.toml".text = ''
      id = "vim-herdr-navigation"
      name = "Vim Herdr Navigation"
      version = "0.1.0"
      min_herdr_version = "0.7.0"
      description = "Seamless Ctrl+h/j/k/l navigation across herdr panes and Vim/Neovim splits"
      platforms = ["linux", "macos"]

      [[actions]]
      id = "left"
      title = "Navigate left (Vim/herdr)"
      contexts = ["global"]
      command = ["bash", "navigate.sh", "left"]

      [[actions]]
      id = "down"
      title = "Navigate down (Vim/herdr)"
      contexts = ["global"]
      command = ["bash", "navigate.sh", "down"]

      [[actions]]
      id = "up"
      title = "Navigate up (Vim/herdr)"
      contexts = ["global"]
      command = ["bash", "navigate.sh", "up"]

      [[actions]]
      id = "right"
      title = "Navigate right (Vim/herdr)"
      contexts = ["global"]
      command = ["bash", "navigate.sh", "right"]
    '';

    # Navigation script (herdr side)
    home.file."${herdrPluginDir}/navigate.sh" = {
      text = ''
        #!/usr/bin/env bash
        set -euo pipefail

        dir="''${1:?usage: navigate.sh <left|down|up|right>}"
        herdr="''${HERDR_BIN_PATH:-herdr}"
        pane="''${HERDR_PANE_ID:-}"

        case "$dir" in
          left)  key="ctrl+h" ;;
          down)  key="ctrl+j" ;;
          up)    key="ctrl+k" ;;
          right) key="ctrl+l" ;;
          *) echo "navigate.sh: unknown direction: $dir" >&2; exit 2 ;;
        esac

        vim_re='^g?(view|l?n?vim?x?)(diff)?$'
        passthrough_re="''${HERDR_NAV_PASSTHROUGH_RE:-}"

        forward=0
        if [ -n "$pane" ] && command -v jq >/dev/null 2>&1; then
          if "$herdr" pane process-info --current 2>/dev/null \
            | jq -e --arg vim "$vim_re" --arg pass "$passthrough_re" \
                '.result.process_info.foreground_processes[]?.name
                 | ascii_downcase
                 | select(test($vim) or ($pass != "" and (try test($pass) catch false)))' >/dev/null 2>&1; then
            forward=1
          fi
        fi

        if [ "$forward" -eq 1 ]; then
          exec "$herdr" pane send-keys "$pane" "$key"
        else
          exec "$herdr" pane focus --direction "$dir" --current
        fi
      '';
      executable = true;
    };

    # Freebuff plugin (herdr-freebuff-plugin), vendored verbatim from
    # https://github.com/TheMetalStorm/herdr-freebuff-plugin. The freebuff Nix
    # package (flake/packages/freebuff) already spawns its lifecycle watcher; the
    # plugin supplies the pane entrypoints, setup/notify actions, and the
    # agent-detection override.
    home.file."${herdrFreebuffPluginDir}" = {
      source = ./freebuff-plugin;
      recursive = true;
    };

    # Herdr config with vim-herdr-navigation keybindings
    xdg.configFile."herdr/config.toml".text = ''
      onboarding = false

      [keys]
      prefix = "ctrl+space"

      [[keys.command]]
      key = "ctrl+h"
      type = "plugin_action"
      command = "vim-herdr-navigation.left"
      description = "navigate left (vim/herdr)"

      [[keys.command]]
      key = "ctrl+j"
      type = "plugin_action"
      command = "vim-herdr-navigation.down"
      description = "navigate down (vim/herdr)"

      [[keys.command]]
      key = "ctrl+k"
      type = "plugin_action"
      command = "vim-herdr-navigation.up"
      description = "navigate up (vim/herdr)"

      [[keys.command]]
      key = "ctrl+l"
      type = "plugin_action"
      command = "vim-herdr-navigation.right"
      description = "navigate right (vim/herdr)"

      [[keys.command]]
      key = "prefix+f"
      type = "plugin_action"
      command = "herdr-file-viewer.open-file-viewer"
      description = "open file viewer"

      [[keys.command]]
      key = "prefix+shift+f"
      type = "plugin_action"
      command = "herdr-file-viewer.open-file-viewer-tab"
      description = "open file viewer (tab)"

      [[keys.command]]
      key = "prefix+p"
      type = "plugin_action"
      command = "jt.command-palette.open"
      description = "command palette"

      [[keys.command]]
      key = "prefix+o"
      type = "plugin_action"
      command = "cloudmanic.herdr-plus.projects"
      description = "herdr-plus: projects"

      [[keys.command]]
      key = "prefix+shift+o"
      type = "plugin_action"
      command = "cloudmanic.herdr-plus.quick-actions"
      description = "herdr-plus: quick actions"

      [[keys.command]]
      key = "prefix+slash"
      type = "plugin_action"
      command = "persiyanov.reviewr.toggle"
      description = "reviewr: toggle code review sidebar"

      [[keys.command]]
      key = "prefix+b"
      type = "pane"
      command = "freebuff"
      description = "freebuff: new task"

      [[keys.command]]
      key = "prefix+shift+b"
      type = "pane"
      command = "freebuff --continue"
      description = "freebuff: resume last session"

      [terminal]
      default_shell = "fish"

      ${config.aliyss.themeGenerators.herdr}

      [advanced]
      scrollback_limit_bytes = 10485760

      # `herdr --remote <host>` starts a client on the remote inside an
      # inherited herdr environment, which herdr otherwise refuses as
      # "nested herdr is disabled by default". Remote attach needs this.
      [experimental]
      allow_nested = true

      [ui]
      mouse_capture = true
      pane_borders = true
      pane_gaps = true
    '';

    # Link plugin on activation if not already linked
    home.activation.linkHerdrPlugin = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if ${herdrPkg}/bin/herdr plugin list 2>/dev/null | grep -q "vim-herdr-navigation"; then
        :
      else
        ${herdrPkg}/bin/herdr plugin link "${herdrPluginDir}" 2>/dev/null || true
      fi

      if ${herdrPkg}/bin/herdr plugin list 2>/dev/null | grep -q "freebuff.integration"; then
        :
      else
        ${herdrPkg}/bin/herdr plugin link "${herdrFreebuffPluginDir}" 2>/dev/null || true
      fi
    '';
  };
}
