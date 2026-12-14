#!/bin/sh
# Set the phone's HTTP proxy on the network it is connected to, or clear it.
#
#   wifi-proxy.sh on [host:]port [exclusions]   # set  (port only => 127.0.0.1)
#   wifi-proxy.sh off                           # clear
#   wifi-proxy.sh status                        # show what is set
#
# Writes Settings.Global.http_proxy — the key ConnectivityService reads to pick
# the proxy for every network that has no proxy of its own, which is the Wi-Fi
# you are on right now (and mobile data). The per-network proxy in the Wi-Fi
# network's own settings is a different value that lives in WifiConfigStore.xml
# and cannot be written from a shell; use the Settings UI for that one.
#
# Needs root: without it `settings` runs as the Termux app uid and dies with
# "SecurityException: ... requires android.permission.INTERACT_ACROSS_USERS".
# KernelSU's su is asked for each call, same as clear-homeless-shelter.sh.
#
# Clearing: `settings delete global http_proxy` does not reset it live,
# `settings put global http_proxy :0` does.
set -eu

# Overridable so the argument handling can be exercised with a stub.
SETTINGS=${SETTINGS:-/system/bin/settings}
KEY=http_proxy
EXCLUSIONS_KEY=global_http_proxy_exclusion_list
DEFAULT_HOST=127.0.0.1
DEFAULT_PORT=8080

die() {
    printf 'wifi-proxy: %s\n' "$*" >&2
    exit 1
}

usage() {
    status=$1
    {
        printf 'usage: wifi-proxy.sh on [host:]port [exclusions]\n'
        printf '       wifi-proxy.sh off\n'
        printf '       wifi-proxy.sh status\n'
    } >&2
    exit "$status"
}

# Run `settings` as root (KernelSU su takes one command string).
as_root() {
    su -c "$1"
}

require_root() {
    root_id=$(su -c id 2>/dev/null) || root_id=
    case "$root_id" in
    *uid=0*) ;;
    *) die "no root — run this on the rooted phone (KernelSU su); see aliyss-phone/README.md" ;;
    esac
}

cmd_on() {
    [ $# -ge 1 ] || usage 2
    target=$1
    exclusions=${2:-}

    case "$target" in
    *:*) host=${target%:*}; port=${target##*:} ;;
    *[!0-9]*) host=$target; port=$DEFAULT_PORT ;;
    *) host=$DEFAULT_HOST; port=$target ;;
    esac

    # The values end up inside a root shell string, so keep them to characters
    # that cannot carry shell syntax. IPv6 literals: use the Settings UI.
    case "$host" in
    '') die "empty host in '$target'" ;;
    *[!A-Za-z0-9._-]*) die "bad host '$host' — letters, digits, '.', '-', '_' only" ;;
    esac
    case "$port" in
    '' | *[!0-9]*) die "bad port '$port' — expected [host:]port, e.g. 10.0.0.5:8080" ;;
    esac
    [ "${#port}" -le 5 ] || die "port out of range: $port"
    [ "$port" -ge 1 ] && [ "$port" -le 65535 ] || die "port out of range: $port"

    # Everything is validated before the first `settings put`, so a rejected
    # argument never leaves the proxy half-applied.
    if [ -n "$exclusions" ]; then
        case "$exclusions" in
        *[!A-Za-z0-9.,*-]*) die "bad exclusions '$exclusions' — comma-separated hosts, e.g. 'localhost,127.0.0.1,*.local'" ;;
        esac
    fi

    as_root "$SETTINGS put global $KEY $host:$port"
    if [ -n "$exclusions" ]; then
        as_root "$SETTINGS put global $EXCLUSIONS_KEY $exclusions"
    fi

    printf 'proxy set: %s:%s\n' "$host" "$port"
}

cmd_off() {
    as_root "$SETTINGS put global $KEY :0"
    printf 'proxy cleared\n'
}

cmd_status() {
    current=$(as_root "$SETTINGS get global $KEY" 2>/dev/null) || current=
    case "$current" in
    '' | ':0' | 'null') printf 'no proxy set\n' ;;
    *) printf 'proxy: %s\n' "$current" ;;
    esac
}

[ $# -ge 1 ] || usage 2
require_root

command=$1
shift
case "$command" in
on | set) cmd_on "$@" ;;
off | clear) cmd_off ;;
status | show) cmd_status ;;
-h | --help | help) usage 0 ;;
*) usage 2 ;;
esac
