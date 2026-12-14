{
  pkgs,
  lib,
  config,
  ...
}: let
  # SMB/CIFS *file* shares (e.g. campus file servers reachable over the VPN).
  # Printing over SMB is a separate concern — see modules/services/printing.nix
  # and home-manager/apps/printing.nix.
  #
  # The transport already exists: services.gvfs.enable (modules/services/misc.nix)
  # installs gvfs with its smb backend (gvfsd-smb / gvfsd-smb-browse, linked
  # against samba's libsmbclient) and enables fuse plus the dbus/systemd units
  # that activate it on demand. What was missing is anything able to drive it:
  #
  #   - `gio mount smb://host/share` is glib's CLI for exactly that, but glib's
  #     CLI lives in its `bin` output, which is not on PATH by default.
  #   - `smbclient` (samba) to list shares and debug auth. Samba only reaches the
  #     store as a CUPS dependency for printing, so its bin/ was never on PATH.
  #
  # No GUI file manager is installed (misc.nix ships no Nautilus/Thunar/Dolphin),
  # so gvfs is driven from the shell instead; mounts land under
  # /run/user/$UID/gvfs/ and are browsable from yazi/foot.
  #
  # Auth: the VPN itself is SSO (`vpn-launch fhnw` → SAML/MFA), but that SSO
  # does not carry over to the file share. The server is an ordinary Windows/AD
  # server and wants the AD account over NTLM: user + password, and a domain
  # only if it insists on one. There is no separate "file share password" — it
  # is the same AD account as Windows/eduroam, which is exactly why SSO-only
  # users may not remember it. Set SMB_USER (and SMB_DOMAIN if needed) and they
  # go into the URI as smb://DOMAIN;user@host/share, so gio prompts for the
  # password alone; it then stores it in the session keyring (greetd/hyprlock
  # already unlock it — see modules/services/greetd.nix), and later mounts of
  # the same share are silent.
  #
  # SMB_DOMAIN is what catches people out: with it unset the login goes out as
  # WORKGROUP\<user> and an AD server only ever answers NT_STATUS_LOGON_FAILURE.
  # It wants the *NetBIOS* domain name (EDU for the FHNW file server), not the
  # DNS domain and not the UPN suffix the account's mail address uses. That name
  # is readable from the server itself, because the NTLM challenge (sent before
  # the login is validated, so no credentials and no lockout risk) carries the
  # domain in its target-info AV pairs:
  #
  #   smbclient -L //<server> -U 'nosuchuser%badpass' -d 10 2>&1 | \
  #     grep -E 'AvNbDomainName|AvDnsDomainName|AvDnsTreeName'
  #   # fserv113.edu.ds.fhnw.ch answers:  EDU / edu.ds.fhnw.ch / ds.fhnw.ch
  #
  # (libsmbclient — what gvfsd-smb itself uses — additionally reads
  # ~/.smb/smb.conf and ~/.smb/smb.conf.append, so a `[global]` setting like
  # `client min protocol = SMB2` can be pinned there per user if some server
  # ever negotiates badly.)
  #
  # Account naming: the logon name is not necessarily the mail address. What
  # works against this server is the UPN (silyas.bieri@students.fhnw.ch), while
  # the plain name is not a principal of the AD domain at all — so SMB_USER must
  # be the UPN, and SMB_DOMAIN must stay unset (the UPN carries its own domain;
  # a domain prefix would turn it into DOMAIN\user@domain, which is not a logon
  # name). Two consequences worth knowing:
  #   - gvfs cannot be told "no domain" through the URI (an empty domain still
  #     prompts), so the first NTLM login asks for a Domain — clear the field
  #     instead of accepting WORKGROUP. Kerberos has no such dialog at all.
  #   - kinit needs -E (enterprise name) for a UPN; `smb -k` does that, and the
  #     same command with stdin at EOF is a safe way to ask an AD KDC whether an
  #     account exists, since the KDC answers before any password is sent
  #     (a password prompt means it exists, 'Client not found' means it does not).
  #
  # Kerberos SSO — `smb -k <site>` — is what removes the login dialog entirely.
  # An AD server has no anonymous access (this one refuses credential-free
  # sessions and its guest account is disabled), so an identity always has to be
  # presented; a ticket from kinit is that identity, which is exactly how the
  # FHNW-managed, domain-joined Macs and PCs end up with no login at all —
  # they already hold one. The realm and credential-cache side is system-wide
  # config (modules/services/kerberos.nix); this script only decides when to use
  # the ticket. With a valid ticket the mount URI is left deliberately bare:
  # embedding user/domain is what makes libsmbclient fall back to NTLM and gio
  # pop the password dialog. SMB_KERBEROS=1 makes that strict (fail instead of
  # falling back), SMB_KERBEROS=0 disables it. Without a ticket nothing changes:
  # the AD account + password are used as before.
  #
  # Speed: gvfs is the *slow* path, and the reason is structural rather than
  # tunable. Samba's libsmbclient issues one request at a time, and gvfs adds a
  # FUSE hop, so each operation costs several serialised round trips — measured
  # over the FHNW VPN (23-163 ms RTT): one stat = 5 round trips = 281 ms, one
  # `ls -l` entry = ~190 ms, listing the share root = 4.0 s. A site therefore
  # points at a kernel CIFS mount instead when it can (SMB_CIFS, see
  # modules/services/cifs.nix): the kernel keeps a window of SMB2 requests in
  # flight and returns a directory listing with its attributes in bulk, which
  # removes the RTT-per-entry cost. `smb <site>` prefers that mount and falls
  # back to gvfs when the site has none.
  #
  # Usage — site config lives in ~/Documents/smb/<site>/.env, never in the repo
  # (same pattern as printer-setup / vpn-launch):
  #
  #   SMB_SERVER="fs.example.ch"   # required
  #   SMB_SHARE="data"             # optional: omit to browse the server itself
  #   SMB_USER="user"              # optional: skips the username prompt
  #   SMB_DOMAIN="DOMAIN"          # optional: AD/NetBIOS domain
  #   SMB_REALM="EDU.DS.FHNW.CH"   # optional: Kerberos realm (default: derived)
  #   SMB_KERBEROS=1               # optional: never fall back to a password
  #   SMB_CIFS="/mnt/fhnw"         # optional: mountpoint of a kernel cifs mount
  #   SMB_CIFS_CREDS=".../creds"   # optional: credential file for it (0600)
  #   SMB_CD="HGK/x"               # optional: where `smb` lands (see below)
  #   SMB_WRITE_DIR="FHNW/x"       # optional: folder `smb -t` may write-test
  #
  #   smb fhnw                     # one-liner: mount + cd into the share
  #   smb -u fhnw                  # unmount
  #   smb -l fhnw                  # list the server's shares (smbclient login check)
  #   smb -k fhnw                  # kinit: get a ticket, after which mounts ask nothing
  #   smb -t fhnw                  # login check, without mounting
  #   smb -c fhnw                  # write the cifs credential file (password: once)
  #   smb -o fhnw                  # mount + open yazi there
  #
  # Run `smb -t fhnw` first: it goes straight at the server with the same
  # credentials the mount would use, so the error is smbclient's precise
  # NT_STATUS instead of gio's "could not mount". It is a *read* check: the share
  # root of fhnw is read-only for ordinary accounts, so a mkdir probe there only
  # ever answers ACCESS_DENIED and creates nothing useful. Set SMB_WRITE_DIR to a
  # folder the account may actually write to and -t will test that too, before
  # anything is moved into the share.
  #
  # Bring the VPN up first (`vpn-launch fhnw`): the share only exists while the
  # route to the server does, and fhnw is an on-demand connection.
  smbDir = "/home/aliyss/Documents/smb";

  # Everything human-readable goes to stderr and the mount path is the only
  # thing on stdout, because `gio mount` writes its login prompt to *stdout*.
  # Capturing stdout (as the `smb` function below does) would hide that prompt,
  # so gio is invoked with 1>&2 and stdout stays a clean, capturable path.
  smbShare = pkgs.writeShellScriptBin "smb-share" ''
    set -euo pipefail

    SMB_DIR="${smbDir}"
    GVFS_DIR="/run/user/$(id -u)/gvfs"
    GIO="${pkgs.glib.bin}/bin/gio"

    usage() {
      cat <<'EOF'
    Mount an SMB share and print the path it is mounted at.

      smb-share [site]         mount if needed, print the gvfs path
      smb-share -u [site]      unmount
      smb-share -l [site]      list the shares on the server (smbclient)
      smb-share -k [site]      get a Kerberos ticket, so mounts need no password
      smb-share -t [site]      check login (read-only; SMB_WRITE_DIR adds a write test)
      smb-share -c [site]      store the password the cifs mount reads (0600)
      smb-share -o [site]      mount if needed, then open yazi in it

    Sites live in ${smbDir}/<site>/.env:
      SMB_SERVER="fs.example.ch"   # required
      SMB_SHARE="data"             # optional: omit to browse the server
      SMB_USER="user"              # optional: skips the username prompt
      SMB_DOMAIN="DOMAIN"          # optional: AD/NetBIOS domain
      SMB_REALM="EDU.DS.FHNW.CH"   # optional: Kerberos realm (default: derived)
      SMB_KERBEROS=1               # optional: never fall back to a password
      SMB_CD="HGK/x"               # optional: folder `smb` cds into after mounting
      SMB_WRITE_DIR="FHNW/x"       # optional: folder -t may write-test in

    Without a site argument the only configured site is used, otherwise you get
    an fzf picker. The fish function `smb <site>` mounts and cds into the share.
    EOF
    }

    MODE=mount
    SITE=""
    while [ $# -gt 0 ]; do
      case "$1" in
        -u | --unmount) MODE=unmount ;;
        -l | --list) MODE=list ;;
        -k | --kinit) MODE=kinit ;;
        -c | --creds) MODE=creds ;;
        -t | --test) MODE=test ;;
        -o | --open) MODE=open ;;
        -h | --help)
          usage
          exit 0
          ;;
        -*)
          echo "smb-share: unknown option '$1'" >&2
          usage >&2
          exit 2
          ;;
        *) SITE="$1" ;;
      esac
      shift
    done

    if [ -z "$SITE" ]; then
      SITES=""
      if [ -d "$SMB_DIR" ]; then
        SITES=$(find "$SMB_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort || true)
      fi
      COUNT=$(printf '%s\n' "$SITES" | grep -c . || true)
      if [ "$COUNT" -eq 0 ]; then
        echo "smb-share: no shares configured — create $SMB_DIR/<site>/.env with SMB_SERVER=... and SMB_SHARE=..." >&2
        exit 1
      elif [ "$COUNT" -eq 1 ]; then
        SITE=$(printf '%s\n' "$SITES" | head -1)
      else
        SITE=$(printf '%s\n' "$SITES" | ${pkgs.fzf}/bin/fzf --prompt="Select SMB share: " || true)
        [ -n "$SITE" ] || exit 1
      fi
    fi

    ENV_FILE="$SMB_DIR/$SITE/.env"
    if [ ! -f "$ENV_FILE" ]; then
      echo "smb-share: missing $ENV_FILE (needs SMB_SERVER, optional SMB_SHARE/SMB_USER/SMB_DOMAIN)" >&2
      exit 1
    fi
    # shellcheck disable=SC1090
    set -a
    . "$ENV_FILE"
    set +a

    # SMB_HOST is accepted as an alias for SMB_SERVER.
    SERVER="''${SMB_SERVER:-''${SMB_HOST:-}}"
    if [ -z "$SERVER" ]; then
      echo "smb-share: SMB_SERVER not set in $ENV_FILE" >&2
      exit 1
    fi
    SHARE="''${SMB_SHARE:-}"
    SMB_USERNAME="''${SMB_USER:-}"
    DOMAIN="''${SMB_DOMAIN:-}"

    # Where `smb <site>` lands (SMB_CD in the .env). A relative value is resolved
    # inside whichever mount came up; an absolute one is used as it is, which is
    # how a site lands in a folder of a *second* mount. That is the normal case
    # here: the namespace is full of DFS links to other servers (HGK/E1430_IDCE
    # lives on fsemu14, not on fserv113) and each of those needs its own mount,
    # so /mnt/fhnw-hgk/E1430_IDCE/E1430_IDCE_Bachelor_2026 is a path the fhnw
    # site can only name, not reach through its own mount.
    LANDING="''${SMB_CD:-}"
    landing_path() {
      base="$1"
      if [ -z "$LANDING" ]; then
        printf '%s\n' "$base"
        return 0
      fi
      case "$LANDING" in
        /*) TARGET="$LANDING" ;;
        *) TARGET="$base/''${LANDING#/}" ;;
      esac
      if [ -d "$TARGET" ]; then
        printf '%s\n' "$TARGET"
        return 0
      fi
      case "$LANDING" in
        /*)
          # An absolute landing target lives in *another* mount (the FHNW tree
          # links to other servers), so its absence means that mount is down —
          # not that this one failed. Land on the share root instead: the mount
          # is usable and taking the whole `smb` down over it only hides that.
          echo "smb-share: SMB_CD=$LANDING does not exist — its cifs mount is not up;" >&2
          echo "smb-share: landing on $base instead (see: journalctl -k | grep cifs)" >&2
          printf '%s\n' "$base"
          ;;
        *)
          echo "smb-share: SMB_CD=$LANDING is not a directory (mount: $base)" >&2
          echo "smb-share: fix or drop SMB_CD in $ENV_FILE" >&2
          return 1
          ;;
      esac
    }

    # A kernel CIFS mount, when the site has one (modules/services/cifs.nix).
    # Systemd owns it as an automount, so this script only has to wake it up and
    # check it is what it claims to be — after which even a plain `ls` is fast.
    CIFS="''${SMB_CIFS:-}"
    CIFS_CREDS="''${SMB_CIFS_CREDS:-$SMB_DIR/$SITE/creds}"
    cifs_ready() {
      [ -n "$CIFS" ] || return 1
      [ -d "$CIFS" ] || return 1
      # Stat'ing the mountpoint only ever returns systemd's autofs stub; reading
      # the directory is what triggers the real mount (and blocks until it is
      # done, or fails).
      ls -A "$CIFS" >/dev/null 2>&1 || true
      "${pkgs.util-linux}/bin/findmnt" -n -M "$CIFS" -o FSTYPE 2>/dev/null | grep -qx cifs
    }
    # When the mount is not there, the reason is in the unit's own log (mount
    # error(13), the server's NT status, a missing credentials file), so show it
    # rather than guessing.
    cifs_why() {
      echo "smb-share: $CIFS did not come up as cifs — last lines from systemd:" >&2
      # No 2>/dev/null in front of the >&2: redirections are applied left to
      # right, so that order would point stdout at /dev/null too and print
      # nothing at all.
      "${pkgs.systemd}/bin/journalctl" -u "$(cifs_unit)" -n 6 --no-pager >&2 ||
        echo "smb-share: (cannot read the journal; try: journalctl -u $(cifs_unit))" >&2
    }
    # /mnt/fhnw -> mnt-fhnw, the name systemd gives the .mount/.automount unit.
    # The name has to be *escaped*, not just slash-to-dash: /mnt/fhnw gives
    # mnt-fhnw.mount, but a dash inside a path component is itself escaped, so
    # /mnt/fhnw-hgk is mnt-fhnw\x2dhgk.mount, and the plain spelling is not an
    # alias (systemctl says "Unit mnt-fhnw-hgk.automount not found").
    cifs_unit() {
      "${pkgs.systemd}/bin/systemd-escape" -p --suffix=mount "$CIFS"
    }
    cifs_automount() {
      "${pkgs.systemd}/bin/systemd-escape" -p --suffix=automount "$CIFS"
    }

    # Kerberos comes first, because it is the one path with nothing to ask for.
    # A member server's FQDN is <host>.<AD DNS domain>, so uppercasing the
    # server's DNS domain gives its realm — the AD convention, and the value
    # [domain_realm]/default_realm in /etc/krb5.conf already agree with. An
    # account that lives elsewhere in the forest needs SMB_REALM in the .env.
    KLIST="${pkgs.krb5}/bin/klist"
    KINIT="${pkgs.krb5}/bin/kinit"
    REALM="''${SMB_REALM:-}"
    if [ -z "$REALM" ]; then
      SERVER_DOMAIN="''${SERVER#*.}"
      REALM="''${SERVER_DOMAIN^^}"
    fi
    HAVE_TICKET=0
    # klist -s exits 0 only when a cache exists *and* is unexpired, so an expired
    # ticket falls back to the password instead of failing the mount.
    if "$KLIST" -s >/dev/null 2>&1 && "$KLIST" 2>/dev/null | grep -q "@$REALM"; then
      HAVE_TICKET=1
    fi
    USE_KRB=0
    case "''${SMB_KERBEROS:-auto}" in
      0 | no | false)
        USE_KRB=0
        ;;
      1 | yes | true)
        if [ "$HAVE_TICKET" = "1" ]; then
          USE_KRB=1
        else
          echo "smb-share: SMB_KERBEROS is on but there is no valid ticket for $REALM" >&2
          echo "smb-share: run 'smb-share -k $SITE' to get one, or drop SMB_KERBEROS from $ENV_FILE" >&2
          exit 1
        fi
        ;;
      *)
        if [ "$HAVE_TICKET" = "1" ]; then
          USE_KRB=1
        fi
        ;;
    esac

    # Credentials can ride in the URI (smb://DOMAIN;user@server/share), which
    # collapses gio's prompt to the password alone. Without them it also asks
    # for the user (defaulting to the local account name) and a domain
    # (defaulting to WORKGROUP).
    #
    # With a ticket there is deliberately nothing to embed: a bare URI is what
    # lets libsmbclient log in from the credential cache instead of falling back
    # to NTLM (and so gio to a password dialog).
    AUTH=""
    if [ "$USE_KRB" = "0" ] && [ -n "$SMB_USERNAME" ]; then
      if [ -n "$DOMAIN" ]; then
        AUTH="$DOMAIN;$SMB_USERNAME@"
      else
        AUTH="$SMB_USERNAME@"
      fi
    fi

    URI="smb://$AUTH$SERVER"
    if [ -n "$SHARE" ]; then
      URI="$URI/$SHARE"
    fi

    # gvfs exposes smb mounts as /run/user/$UID/gvfs/smb-share:server=H,share=S
    # (a ,user=U,domain=D suffix is appended when those were part of the login),
    # so match on the prefix rather than guessing the exact spelling.
    mount_point() {
      pattern="$GVFS_DIR/smb-share:server=$SERVER"
      if [ -n "$SHARE" ]; then
        pattern="$pattern,share=$SHARE"
      fi
      for d in "$pattern"*; do
        if [ -d "$d" ]; then
          printf '%s\n' "$d"
          return 0
        fi
      done
      return 1
    }

    case "$MODE" in
      unmount)
        if [ -n "$CIFS" ]; then
          echo "smb-share: $CIFS is a system mount rather than a gvfs one, and it also drops" >&2
          echo "smb-share: itself after x-systemd.idle-timeout. To stop it now:" >&2
          echo "smb-share:   sudo systemctl stop $(cifs_automount)" >&2
          exit 0
        fi
        if MOUNTPOINT=$(mount_point); then
          # Through gvfs so it also drops the cached connection; fall back to
          # the mountpoint (gio accepts a location) if the URI no longer routes.
          "$GIO" mount -u "$URI" 2>/dev/null || "$GIO" mount -u "$MOUNTPOINT"
          if mount_point >/dev/null; then
            echo "smb-share: $MOUNTPOINT is still mounted" >&2
            exit 1
          fi
          echo "smb-share: unmounted $URI" >&2
        else
          echo "smb-share: $URI is not mounted" >&2
        fi
        ;;
      list)
        # Same account as the mount, so this doubles as a login check without
        # touching gvfs. -W is only needed when the server wants a domain.
        LIST_ARGS=(-L "//$SERVER")
        if [ -n "$SMB_USERNAME" ]; then
          LIST_ARGS+=(-U "$SMB_USERNAME")
        fi
        if [ -n "$DOMAIN" ]; then
          LIST_ARGS+=(-W "$DOMAIN")
        fi
        exec ${pkgs.samba}/bin/smbclient "''${LIST_ARGS[@]}"
        ;;
      kinit)
        # The whole SSO in one step: one password entry buys a ticket that
        # libsmbclient (gvfsd-smb's backend) reuses, so mounts stop asking until
        # the ticket expires. Realm/ccache config: modules/services/kerberos.nix.
        if [ -z "$SMB_USERNAME" ]; then
          echo "smb-share: set SMB_USER in $ENV_FILE — kinit needs a principal" >&2
          exit 1
        fi
        # A UPN (name@students.fhnw.ch) is the AD logon name for accounts whose
        # sAMAccountName differs from the mail address — such an account is only
        # findable through AD's UPN lookup, which is what kinit -E (enterprise
        # name) asks the KDC for. Plain names go in as user@realm instead.
        case "$SMB_USERNAME" in
          *@*)
            PRINCIPAL="$SMB_USERNAME"
            KINIT_ARGS=(-E)
            ;;
          *)
            PRINCIPAL="$SMB_USERNAME@$REALM"
            KINIT_ARGS=()
            ;;
        esac
        echo "smb-share: getting a ticket for $PRINCIPAL ..." >&2
        # kinit prompts on the terminal itself, so the password never reaches an
        # argv or a variable of this script.
        if ! "$KINIT" "''${KINIT_ARGS[@]}" "$PRINCIPAL"; then
          echo "smb-share: kinit failed." >&2
          echo "smb-share: 'Client not found' means SMB_USER is not a logon name of this domain." >&2
          echo "smb-share: Test any candidate without sending credentials (a prompt means the" >&2
          echo "smb-share: account exists, 'not found' means it does not):" >&2
          echo "smb-share:   kinit -E '<user>@<mail-domain>' </dev/null" >&2
          echo "smb-share: Wrong realm? SMB_REALM in $ENV_FILE overrides the default ($REALM)." >&2
          exit 1
        fi
        "$KLIST" >&2
        echo "smb-share: ticket acquired — 'smb $SITE' now mounts without a password prompt" >&2
        ;;
      creds)
        # The kernel mount reads its password from a file, so write it here: the
        # secret never reaches an argv (which ps would show), a shell variable of
        # the caller, or this script's output.
        if [ -z "$CIFS" ]; then
          echo "smb-share: set SMB_CIFS in $ENV_FILE first (the mountpoint it belongs to)" >&2
          exit 1
        fi
        if [ -z "$SMB_USERNAME" ]; then
          echo "smb-share: set SMB_USER in $ENV_FILE — the credential file needs a username" >&2
          exit 1
        fi
        # Read one line: from the terminal, or from a pipe so the clipboard can
        # be used instead (a hidden prompt is what the glitches below come from).
        # -s keeps the secret off the screen when stdin is the terminal; on a
        # pipe it is a no-op, and the trailing || turns EOF into an empty read
        # instead of a set -e exit.
        if [ -t 0 ]; then
          printf 'smb-share: AD password for %s (stored in %s, mode 0600): ' "$SMB_USERNAME" "$CIFS_CREDS" >&2
        fi
        IFS= read -rs PASSWORD || PASSWORD=""
        if [ -t 0 ]; then
          printf '\n' >&2
        fi
        # A terminal can inject escape sequences *into* a hidden prompt: focus
        # events (ESC[I / ESC[O) do it every time the window changes focus, and
        # they land in the middle of the secret. No password typed at a prompt
        # contains control bytes, so drop them and say so — silently storing a
        # mangled secret only shows up later as a login failure.
        CLEAN=$(printf '%s' "$PASSWORD" | tr -d '\001-\037\177')
        if [ "$CLEAN" != "$PASSWORD" ]; then
          echo "smb-share: removed terminal control bytes from the input (focus events?)." >&2
          echo "smb-share: if auth still fails, paste the password without the window losing focus." >&2
        fi
        unset PASSWORD
        if [ -z "$CLEAN" ]; then
          echo "smb-share: nothing to store — no password was read" >&2
          exit 1
        fi
        mkdir -p "$(dirname "$CIFS_CREDS")"
        umask 077
        if ! {
          printf 'username=%s\n' "$SMB_USERNAME"
          printf 'password=%s\n' "$CLEAN"
        } >"$CIFS_CREDS"; then
          echo "smb-share: cannot write $CIFS_CREDS" >&2
          exit 1
        fi
        chmod 600 "$CIFS_CREDS"
        unset CLEAN PASSWORD
        echo "smb-share: wrote $CIFS_CREDS" >&2
        echo "smb-share: the mount reads it next time it mounts; to apply it now:" >&2
        echo "smb-share:   sudo systemctl restart $(cifs_automount)" >&2
        ;;
      test)
        # Pre-flight check against the server itself, never against gvfs: same
        # credentials (the Kerberos ticket, or the password) and the same
        # libsmbclient the mount will use, but errors come back as smbclient's
        # NT_STATUS instead of gio's opaque "could not mount". It also proves
        # write access, which is what decides whether files can be moved into
        # the share.
        #
        # Fail here rather than in smbclient's connect timeout.
        if ! timeout 3 bash -c "exec 3<>/dev/tcp/$SERVER/445" 2>/dev/null; then
          echo "smb-share: $SERVER:445 unreachable — is the VPN up? ('vpn-launch $SITE')" >&2
          exit 1
        fi

        # With a kernel mount there is nothing to log in with: the credentials
        # live in a file systemd read at mount time, so this path cannot prompt.
        # If it is not up, say why and test the server directly instead of
        # leaving the check with no answer at all.
        if [ -n "$CIFS" ] && cifs_ready; then
          # Report what a listing costs: speed is the whole reason this path exists.
          T0=$(date +%s%N)
          N=$(ls -1 "$CIFS" 2>/dev/null | grep -c . || true)
          T1=$(date +%s%N)
          echo "smb-share: $CIFS is a cifs mount — listing $N entries took $(( (T1 - T0) / 1000000 )) ms" >&2
          # Read-only unless the site names the folder it may write to: this
          # share's root refuses writes for ordinary accounts, and a check is not
          # worth creating a directory in someone's file server for.
          if [ -n "''${SMB_WRITE_DIR:-}" ]; then
            PROBE="$CIFS/$SMB_WRITE_DIR/.smb-share-write-test-$$"
            if touch "$PROBE" 2>/dev/null && rm -f "$PROBE"; then
              echo "smb-share: OK — read access, and write access in $SMB_WRITE_DIR" >&2
            else
              echo "smb-share: the mount works and reads fine, but writing in $SMB_WRITE_DIR failed." >&2
              echo "smb-share: check SMB_WRITE_DIR in $ENV_FILE." >&2
              exit 1
            fi
          else
            echo "smb-share: OK — login + read access via $CIFS (no write test: set" >&2
            echo "smb-share: SMB_WRITE_DIR in $ENV_FILE to the folder you may write to)" >&2
          fi
          exit 0
        fi
        if [ -n "$CIFS" ]; then
          cifs_why
          echo "smb-share: falling back to checking the server directly (the slow gvfs path)." >&2
        fi

        AUTH_DESC="$SMB_USERNAME"
        if [ -n "$DOMAIN" ]; then
          AUTH_DESC="$DOMAIN\\$SMB_USERNAME"
        else
          AUTH_DESC="WORKGROUP\\$SMB_USERNAME"
        fi

        # A valid ticket means there is nothing to type at all.
        if [ "$USE_KRB" = "1" ]; then
          echo "smb-share: using the Kerberos ticket for $REALM — no password needed" >&2
          SMB_AUTH=(-k)
        else
          if [ -z "$SMB_USERNAME" ]; then
            echo "smb-share: set SMB_USER in $ENV_FILE — without it there is nothing to log in with" >&2
            exit 1
          fi
          if [ ! -t 0 ]; then
            echo "smb-share: -t reads the password from the terminal" >&2
            exit 1
          fi
          # Read the password once and hand it to both probes in a 600 file:
          # never an argv (which ps would show) and never persisted.
          printf 'smb-share: password for %s on %s: ' "$AUTH_DESC" "$SERVER" >&2
          IFS= read -rs PASSWORD
          printf '\n' >&2
          CREDS=$(mktemp) || exit 1
          chmod 600 "$CREDS"
          trap 'rm -f "$CREDS"' EXIT
          {
            printf 'username = %s\n' "$SMB_USERNAME"
            printf 'password = %s\n' "$PASSWORD"
            if [ -n "$DOMAIN" ]; then
              printf 'domain = %s\n' "$DOMAIN"
            fi
          } >"$CREDS"
          unset PASSWORD
          SMB_AUTH=(-A "$CREDS")
        fi

        if [ "$USE_KRB" = "1" ]; then
          echo "smb-share: logging in with the Kerberos ticket ($REALM) ..." >&2
        else
          echo "smb-share: logging in as $AUTH_DESC ..." >&2
        fi
        SMB_OUT=$(${pkgs.samba}/bin/smbclient "''${SMB_AUTH[@]}" -L "//$SERVER" 2>&1 || true)
        if printf '%s\n' "$SMB_OUT" | grep -q 'NT_STATUS'; then
          printf '%s\n' "$SMB_OUT" >&2
          if [ "$USE_KRB" = "1" ]; then
            echo "smb-share: Kerberos login failed. 'Server not found in Kerberos database' means no" >&2
            echo "smb-share: cifs/ SPN exists for '$SERVER' — it is an alias, and the SPN belongs to the" >&2
            echo "smb-share: real host, so put that hostname in SMB_SERVER (fserv113.edu.ds.fhnw.ch)" >&2
            echo "smb-share: and retry. Otherwise check the realm: SMB_REALM=$REALM in $ENV_FILE." >&2
          else
            echo "smb-share: login failed — check SMB_USER/SMB_DOMAIN in $ENV_FILE" >&2
            echo "smb-share: SMB_DOMAIN wants the NetBIOS name (e.g. EDU), not the DNS domain; find it with:" >&2
            echo "smb-share:   smbclient -L //$SERVER -U 'nosuchuser%badpass' -d 10 2>&1 | grep AvNbDomainName" >&2
            echo "smb-share: or stop being asked for a password at all: 'smb-share -k $SITE'" >&2
          fi
          exit 1
        fi
        printf '%s\n' "$SMB_OUT" >&2

        if [ -z "$SHARE" ]; then
          echo "smb-share: OK — login as $AUTH_DESC (no SMB_SHARE set, so nothing to write to)" >&2
        elif [ -z "''${SMB_WRITE_DIR:-}" ]; then
          # Read-only on purpose: the share root of this site denies writes to
          # ordinary accounts, so probing there would only prove that.
          if [ "$USE_KRB" = "1" ]; then
            echo "smb-share: OK — Kerberos login + read access on //$SERVER/$SHARE" >&2
          else
            echo "smb-share: OK — login + read access as $AUTH_DESC on //$SERVER/$SHARE" >&2
          fi
          echo "smb-share: (no write test: set SMB_WRITE_DIR in $ENV_FILE to the folder" >&2
          echo "smb-share: you may write to and re-run this)" >&2
        else
          PROBE=".smb-share-write-test-$$"
          echo "smb-share: write test in //$SERVER/$SHARE/$SMB_WRITE_DIR ..." >&2
          SMB_OUT=$(${pkgs.samba}/bin/smbclient "''${SMB_AUTH[@]}" "//$SERVER/$SHARE/$SMB_WRITE_DIR" -c "mkdir $PROBE; rmdir $PROBE" 2>&1 || true)
          # smbclient exits 0 for a failed -c command, so judge by its output.
          if printf '%s\n' "$SMB_OUT" | grep -q 'NT_STATUS'; then
            printf '%s\n' "$SMB_OUT" >&2
            echo "smb-share: login works, but creating/removing files in $SMB_WRITE_DIR failed." >&2
            echo "smb-share: check SMB_WRITE_DIR in $ENV_FILE, or use a folder your account owns." >&2
            exit 1
          fi
          if [ "$USE_KRB" = "1" ]; then
            echo "smb-share: OK — Kerberos login + write access in $SMB_WRITE_DIR" >&2
          else
            echo "smb-share: OK — login + write access as $AUTH_DESC in $SMB_WRITE_DIR" >&2
          fi
        fi
        echo "smb-share: mount it with 'smb $SITE'" >&2
        ;;
      mount | open)
        # Kernel CIFS first: it is several times faster per operation, and the
        # automount makes it a `cd` away. gvfs remains the fallback for sites
        # that have no such mount.
        if [ -n "$CIFS" ]; then
          if cifs_ready; then
            TARGET=$(landing_path "$CIFS") || exit 1
            if [ "$MODE" = "open" ]; then
              cd "$TARGET"
              exec ${pkgs.yazi}/bin/yazi
            fi
            printf '%s\n' "$TARGET"
            exit 0
          fi
          # Fall back rather than leave the share unreachable, but say so: gvfs
          # is several times slower and the reason is worth fixing.
          cifs_why
          echo "smb-share: falling back to the gvfs mount, which is much slower." >&2
        fi
        # Fail fast when the share is simply not reachable (VPN down) instead of
        # letting gio sit on the connect timeout.
        if ! MOUNTPOINT=$(mount_point); then
          if ! timeout 3 bash -c "exec 3<>/dev/tcp/$SERVER/445" 2>/dev/null; then
            echo "smb-share: $SERVER:445 unreachable — is the VPN up? ('vpn-launch $SITE')" >&2
            exit 1
          fi
        fi
        # gio writes "Enter user and password for share ..." to stdout: send the
        # whole mount to stderr so the prompt stays visible when stdout is
        # captured. stdin is untouched, so the password is read from the tty.
        if ! MOUNTPOINT=$(mount_point); then
          if ! "$GIO" mount "$URI" 1>&2; then
            echo "smb-share: could not mount $URI (wrong password? missing domain? VPN down?)" >&2
            echo "smb-share: test the login with 'smb-share -t $SITE' or set SMB_DOMAIN in $ENV_FILE" >&2
            echo "smb-share: 'smb-share -k $SITE' gets a Kerberos ticket, after which mounts ask nothing" >&2
            exit 1
          fi
          # gvfsd-smb registers the mount asynchronously; wait for the fuse
          # mount to appear rather than assuming it is instant.
          MOUNTPOINT=""
          for _ in $(seq 1 60); do
            if MOUNTPOINT=$(mount_point); then
              break
            fi
            sleep 0.5
          done
          if [ -z "$MOUNTPOINT" ]; then
            echo "smb-share: $URI did not mount (wrong password? missing domain? VPN down?)" >&2
            echo "smb-share: try 'smb-share -t $SITE' to test the login and write access, or set SMB_DOMAIN" >&2
            echo "smb-share: an expired Kerberos ticket is renewed with 'smb-share -k $SITE'" >&2
            exit 1
          fi
        fi
        TARGET=$(landing_path "$MOUNTPOINT") || exit 1
        if [ "$MODE" = "open" ]; then
          cd "$TARGET"
          exec ${pkgs.yazi}/bin/yazi
        fi
        printf '%s\n' "$TARGET"
        ;;
    esac
  '';
in {
  home.packages = [
    pkgs.glib.bin # gio → `gio mount smb://...`
    pkgs.samba # smbclient → share listing / auth debugging
    pkgs.krb5 # kinit/klist → Kerberos ticket instead of the login dialog
    smbShare
  ];

  # A script cannot cd its parent shell, so the "mount and land in the share"
  # part is a function. It captures stdout, which is why smb-share keeps the
  # path there and everything else (including gio's login prompt) on stderr.
  programs.fish.functions = lib.mkIf (!config.aliyss.isPhone) {
    smb = ''
      # Reporting modes write to the terminal; capturing them in the command
      # substitution below would swallow their whole output (only stdout is
      # kept), so hand them straight through instead.
      for arg in $argv
        switch $arg
          case -l --list -t --test -k --kinit -c --creds -u --unmount -h --help
            smb-share $argv
            return $status
        end
      end

      set -l mountpoint (smb-share $argv)
      or return $status
      if test -d "$mountpoint"
        cd "$mountpoint"
        echo "→ $mountpoint"
      end
    '';
  };
}
