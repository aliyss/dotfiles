{
  pkgs,
  lib,
  ...
}: let
  printerDir = "/home/aliyss/Documents/printers";

  # Generic SMB print queue setup. Site config lives under
  # ~/Documents/printers/<site>/.env so the repo stays free of site data.
  #
  # Usage: printer-setup [site] [username]
  #   - no site: pick from the configured sites
  #   - username is prompted when it is not the second argument
  #   - password is always prompted (never read from .env) and ends up only in
  #     root-owned /etc/cups/printers.conf
  #
  # .env keys:
  #   PRINTER_SERVER="print.example.com"   required
  #   PRINTER_SHARE="queue.example.com"    required, also the CUPS queue name
  #   PRINTER_DESC="..."                   optional, defaults to PRINTER_SHARE
  #
  # The PPD is the hplip HP LaserJet 700 M712 PS PPD; change this function if a
  # queue needs another model.
  printSetup = pkgs.writeShellScriptBin "printer-setup" ''
    set -euo pipefail

    SITE="''${1:-}"
    USERNAME="''${2:-}"

    # If only one arg given and it doesn't match a site dir, treat it as username
    if [ -n "$SITE" ] && [ ! -d "${printerDir}/$SITE" ] && [ -z "$USERNAME" ]; then
      USERNAME="$SITE"
      SITE=""
    fi

    if [ -z "$SITE" ]; then
      # Pick site if multiple exist, else use the single one, else error
      sites=$(ls -1 "${printerDir}" 2>/dev/null | tr '\n' ' ')
      count=$(ls -1 "${printerDir}" 2>/dev/null | wc -l)
      if [ "$count" -eq 0 ]; then
        echo "No printer configs found in ${printerDir}/<site>/.env" >&2
        echo "Create one, e.g. ${printerDir}/example/.env with PRINTER_SERVER/SHARE" >&2
        exit 1
      elif [ "$count" -eq 1 ]; then
        SITE=$(ls -1 "${printerDir}" | head -1)
      else
        SITE=$(printf "%s\n" ${printerDir}/*/ | xargs -n1 basename | ${pkgs.fzf}/bin/fzf --prompt="Select printer site: ")
        [ -z "$SITE" ] && exit 1
      fi
    fi

    ENV_FILE="${printerDir}/$SITE/.env"
    if [ ! -f "$ENV_FILE" ]; then
      echo "Missing $ENV_FILE — create it with PRINTER_SERVER, PRINTER_SHARE, PRINTER_DESC" >&2
      exit 1
    fi
    # shellcheck disable=SC1090
    set -a; source "$ENV_FILE"; set +a

    # No hardcoded fallback — repo must stay free of site data
    : "''${PRINTER_SERVER:?PRINTER_SERVER not set in $ENV_FILE}"
    : "''${PRINTER_SHARE:?PRINTER_SHARE not set in $ENV_FILE}"
    SERVER="$PRINTER_SERVER"
    SHARE="$PRINTER_SHARE"
    DESC="''${PRINTER_DESC:-$SHARE}"

    if [ -z "$USERNAME" ]; then
      printf 'Printer username: '
      read -r USERNAME
    fi
    [ -z "$USERNAME" ] && { echo "username required" >&2; exit 1; }

    # smbspool needs /etc/samba/smb.conf
    if [ ! -f /etc/samba/smb.conf ]; then
      echo "Creating minimal /etc/samba/smb.conf (required by smbspool)..."
      mkdir -p /etc/samba
      printf '[global]\n' > /etc/samba/smb.conf
    fi

    PPD=""
    for PPD in /nix/store/*-hplip-*/share/cups/model/HP/hp-laserjet_700_m712-ps.ppd.gz; do
      [ -e "$PPD" ] && break
      PPD=""
    done
    if [ -z "$PPD" ]; then
      echo "hplip PPD not found — rebuild with the printing module first." >&2
      exit 1
    fi

    printf 'Printer password for %s: ' "$USERNAME"
    trap "${pkgs.coreutils}/bin/stty echo 2>/dev/null" EXIT INT TERM
    ${pkgs.coreutils}/bin/stty -echo
    read -r PASSWORD
    ${pkgs.coreutils}/bin/stty echo
    trap - EXIT INT TERM
    echo

    enc() {
      printf '%s' "$1" | ${pkgs.perl}/bin/perl -pe 's/([^A-Za-z0-9_.!~*'"'"'()-])/sprintf("%%%02X", ord($1))/ge'
    }
    USER_ENC=$(enc "$USERNAME")
    PASS_ENC=$(enc "$PASSWORD")

    lpadmin -p "$SHARE" \
      -v "smb://$USER_ENC:$PASS_ENC@$SERVER/$SHARE" \
      -P "$PPD" \
      -D "$DESC" \
      -E

    for j in $(lpstat -W not-completed -o "$SHARE" 2>/dev/null | awk '{print $1}'); do
      lp -i "$j" -H resume 2>/dev/null || true
    done

    echo
    echo "Queue '$SHARE' ready. Jobs now print with the stored account ($SERVER)."
    echo "Manage jobs via: Print Jobs (launcher) or http://localhost:631"
    echo "Remove: sudo lpadmin -x $SHARE"
  '';

  printStatus = pkgs.writeShellScriptBin "printer-status" ''
    echo "=== printer ==="
    lpstat -p -d
    echo "=== jobs (all) ==="
    lpstat -W all -o
    echo "=== job details ==="
    lpstat -W all -o | awk '{print $1}' | while read -r j; do
      lpstat -l -o "$j" 2>/dev/null | grep -E "Status|Alerts" || true
    done
  '';

  # Firefox prints a PDF by re-drawing every page through pdf.js: that
  # rasterises the text and adds its own fit-to-page scaling (Mozilla bugs
  # 811002 / 866574).  The queue also defaulted to Letter, so an A4 sheet was
  # scaled a second time by pdftopdf (verified: 841.89x595.28 -> 612x792,
  # "scaling pages to fit").  Handing the PDF straight to CUPS keeps it A4,
  # 100 %, vector text and the chosen ProRes 1200 resolution.
  printPdf = pkgs.writeShellScriptBin "print-pdf" ''
    set -euo pipefail

    queue="''${PRINTER:-BA14EP30001}"
    # The HGK typography sheets are A4 landscape; -p switches to portrait.
    orientation=4
    quality="ProRes1200"

    usage() {
      cat >&2 <<'EOF'
    usage: print-pdf [-d queue] [-p|-l] file.pdf

      -d queue   CUPS queue (default: BA14EP30001, or $PRINTER)
      -p         portrait
      -l         landscape (default)

    A4, 100 % scale, no fit-to-page, ProRes 1200.  This sends the PDF to CUPS
    unchanged; printing it from Firefox rasterises and rescales it first.
    EOF
    }

    while [ $# -gt 0 ]; do
      case "$1" in
        -d) [ $# -ge 2 ] || { usage; exit 2; }; queue="$2"; shift 2 ;;
        -p) orientation=3; shift ;;
        -l) orientation=4; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
        -*) echo "print-pdf: unknown option: $1" >&2; usage; exit 2 ;;
        *) break ;;
      esac
    done

    if [ $# -ne 1 ]; then
      usage
      exit 2
    fi
    file="$1"

    if [ ! -r "$file" ]; then
      echo "print-pdf: cannot read $file" >&2
      exit 1
    fi
    case "$file" in
      *.pdf|*.PDF) ;;
      *) echo "print-pdf: $file is not a PDF" >&2; exit 2 ;;
    esac

    args=(
      -d "$queue"
      -o media=A4
      -o print-scaling=none
      -o "orientation-requested=$orientation"
    )

    case "$queue" in
      BA14EP30001)
        args+=(-o print-color-mode=monochrome -o "HPPrintQuality=$quality" -o HPEconoMode=False)
        ;;
      HGKiPRESS)
        args+=(-o print-color-mode=color -o Resolution=1200 -o CNTonerSaving=False)
        ;;
    esac

    exec ${pkgs.cups}/bin/lp "''${args[@]}" "$file"
  '';

  printShares = pkgs.writeShellScriptBin "printer-shares" ''
    set -eu

    if [ "$EUID" -ne 0 ]; then
      echo "Run with sudo (it must read /etc/cups/printers.conf):" >&2
      echo "  sudo printer-shares" >&2
      exit 1
    fi

    URI=$(grep -o "smb://[^ <\"]*" /etc/cups/printers.conf | head -1)
    if [ -z "$URI" ]; then
      echo "No smb:// URI found in /etc/cups/printers.conf" >&2
      exit 1
    fi

    rest="''${URI#smb://}"
    userinfo="''${rest%%@*}"
    hostshare="''${rest#*@}"
    SHARE="''${hostshare#*/}"
    HOST="''${hostshare%%/*}"

    dec() { printf '%b' "''${1//%/\\x}"; }
    USER="$(dec "''${userinfo%%:*}")"
    PASS="$(dec "''${userinfo#*:}")"

    echo "Server: $HOST   (queue URI share: $SHARE)"
    echo
    ${pkgs.samba}/bin/smbclient -U "$USER%$PASS" -L "//$HOST" || true
  '';
in {
  home.packages = [
    printSetup
    printStatus
    printShares
    printPdf
  ];

  # Both campus PPDs default to Letter.  A4 is the only paper used here, and
  # an A4 job sent to a Letter-default queue is scaled to ~94 % by pdftopdf.
  # Set the per-user default (no root, no PPD edit); queues that are not
  # installed yet are skipped.  print-pdf passes media=A4 explicitly anyway.
  home.activation.cupsPaperSize = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for q in BA14EP30001 HGKiPRESS; do
      if ${pkgs.cups}/bin/lpstat -p "$q" >/dev/null 2>&1; then
        ${pkgs.cups}/bin/lpoptions -p "$q" -o PageSize=A4
        # InDesign's print script cannot set PPD options; make the quality
        # default apply to its jobs too. print-pdf passes the same values.
        if [ "$q" = BA14EP30001 ]; then
          ${pkgs.cups}/bin/lpoptions -p "$q" \
            -o HPPrintQuality=ProRes1200 -o HPEconoMode=False
        fi
      fi
    done
  '';

  xdg.desktopEntries = {
    printer-setup = {
      name = "Printer Setup";
      genericName = "Printer Setup";
      comment = "Add SMB print queue (config in ~/Documents/printers/<site>/.env)";
      exec = "foot --title \"Printer Setup\" -e printer-setup";
      icon = "printer";
      terminal = false;
      categories = ["System" "Printing"];
    };
    printer-jobs = {
      name = "Print Jobs";
      genericName = "Print Management";
      comment = "View and manage print jobs via the CUPS web interface";
      exec = "${pkgs.xdg-utils}/bin/xdg-open http://localhost:631/jobs/";
      icon = "printer";
      terminal = false;
      categories = ["System" "Printing"];
    };
  };
}
