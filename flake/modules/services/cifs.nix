{...}: let
  # Both mounts authenticate as the same AD account, so they share one
  # credentials file; `smb -c fhnw` writes it (mode 0600, never in the repo). It
  # holds username=silyas.bieri@students.fhnw.ch — the UPN, which is this
  # account's AD logon name (the plain name is not an AD principal at all).
  creds = "/home/aliyss/Documents/smb/fhnw/creds";

  commonOptions = [
    "credentials=${creds}"
    # Root performs the mount, so without uid= the files would show up as
    # root-owned and the user could not write them.
    "uid=1000"
    "gid=100"
    "file_mode=0664"
    "dir_mode=0775"
    # Cache attributes briefly: this is what turns a listing from one round
    # trip per entry into one for the whole directory.
    "actimeo=10"
    "sec=ntlmssp"
    # Neither device below routes through the DFS namespace, and DFS referral
    # handling is precisely what fails in this kernel here (mount error(2):
    # cifs_mount failed w/return code = -2, and -126 on other attempts, with no
    # NT status logged). nodfs keeps the kernel from trying a referral anyway if
    # a server should ever answer STATUS_PATH_NOT_COVERED for one of these
    # names: the error is then the honest tree-connect failure instead of a
    # half-followed referral.
    "nodfs"
    # The shares only exist while the VPN is up, and that is an on-demand
    # connection (modules/core/networking.nix), so never block boot on it.
    "_netdev"
    "nofail"
    # Mounted on first access, dropped again when idle — `smb fhnw` just cds in.
    #
    # NOT "noauto": the `smb` helper wakes this automount up by reading the
    # mount point, and `noauto` also breaks `nixos-rebuild switch` on this
    # nixpkgs, where switch-to-configuration asks systemd for the fstab mount
    # units by name and fails with "Unit mnt-fhnw.mount not loaded" for units
    # that were never loaded (all of them, under noauto).
    #
    # What is guarded instead is the failure mode that actually hurt: a share
    # whose server is gone returns EIO in seconds rather than parking the caller
    # in uninterruptible D-state, and herdr rewrites a saved pane cwd that points
    # into a dead mount before it starts, so a restored session cannot wedge the
    # server into a blank screen (home-manager/apps/herdr.nix).
    "x-systemd.automount"
    "x-systemd.idle-timeout=10min"
    # Give up on a dead server instead of parking the caller in uninterruptible
    # D-state; retrans caps the retries on a soft mount (default 1).
    #
    # NOT "timeo": the SMB client dropped it (`timeo` is not in
    # smb3_fs_parameters in fs/smb/client/fs_context.c any more), and a single
    # unknown parameter fails the *entire* mount with `mount error(22): Invalid
    # argument` — the only trace of it is `cifs: Unknown parameter 'timeo'` in
    # the kernel log, because authentication never even starts. Check a new
    # option against that table (or dmesg) before adding it here.
    "soft"
    "retrans=2"
  ];
in {
  # Kernel CIFS client + on-demand mounts for the FHNW file service.
  #
  # Why this exists instead of the gvfs FUSE mount (home-manager/apps/smb.nix):
  # gvfs goes through Samba's libsmbclient, which issues one request at a time,
  # and adds a FUSE hop on top, so every operation costs several *serialised*
  # round trips. Measured over the FHNW VPN (23-163 ms RTT, ~45 ms typical):
  #
  #   one stat                5 round trips  -> 281 ms
  #   one ls -l entry         2-4 more       -> ~190 ms/entry
  #   listing the share root  2 entries      -> 4.0 s (cold)
  #
  # i.e. a 1000-file directory is 3-5 minutes of browsing, and moving a tree is
  # per-file overhead. The kernel client instead keeps a window of SMB2 requests
  # in flight, returns a directory listing as bulk QueryDirectory responses that
  # already carry the attributes, and caches them (actimeo), so listings and
  # copies stop costing RTT × N.
  #
  # NTLM from a credentials file, not Kerberos (modules/services/kerberos.nix):
  # systemd performs this mount as root, and root holds no Kerberos ticket, so
  # `sec=krb5` would have to be handed a ccache it cannot find. A krb5 mount also
  # stops working when the ticket expires, which is the wrong failure mode for a
  # share that is expected to just be there. `smb -k` still serves the gvfs path.
  #
  # Nor is it only a preference. The namespace is mostly *links* to other
  # servers, and Kerberos cannot follow those at all: `cifs/fsemu14.edu.ds.fhnw.ch`
  # has no SPN in AD, so with a ticket the referral dies as
  #
  #   gse_krb5: creating NEG_TOKEN_INIT for cifs/fsemu14.edu.ds.fhnw.ch failed
  #   session setup failed: NT_STATUS_INVALID_PARAMETER
  #
  # while the identical request with the password from the credentials file
  # succeeds. gvfs is worse still — it cannot enter a DFS link even with the
  # password (`reading directory ...: Resource temporarily unavailable`), which
  # is why the HGK lecture folders need their own mount rather than a subfolder
  # of /mnt/fhnw.
  #
  # Why neither device is the DFSN name: fs.edu.ds.fhnw.ch is a CNAME onto
  # fserv113.edu.ds.fhnw.ch, but it is also the name of a domain-based DFS
  # namespace, so a tree connect to \\fs.edu.ds.fhnw.ch\data answers
  # STATUS_PATH_NOT_COVERED and the client is expected to follow a referral.
  # libsmbclient does that transparently; the kernel client does not get away
  # with it — session setup succeeds, then the mount dies in the referral step
  # with `mount error(2): No such file or directory` and no NT status logged,
  # because nothing about authentication failed. The kernel's own referral cache
  # shows both halves of that:
  #
  #   cat /proc/fs/cifs/dfscache
  #   # cache entry: path=\\fs.edu.ds.fhnw.ch\\data,type=root,ttl=1800,...
  #   #   \FSERV113.edu.ds.fhnw.ch\data (target hint)
  #
  # Naming the referral targets directly skips DFS entirely, and they are the
  # same servers either way (smbclient with the fserv113 name does not even send
  # an FSCTL_DFS_GET_REFERRALS). Keep the namespace name in the site's .env:
  # gvfs follows the referral fine, and `smb -t` is then testing the path the
  # namespace really uses.
  boot.supportedFilesystems = [ "cifs" ];

  # FHNW/HGK namespace: \\fs.edu.ds.fhnw.ch\data, which for the half that
  # matters is a link to this very share (FHNW/E1113_Scanner, HGK/*).
  fileSystems."/mnt/fhnw" = {
    device = "//fserv113.edu.ds.fhnw.ch/data";
    fsType = "cifs";
    options = commonOptions;
  };

  # The HGK lecture trees. HGK/E1430_IDCE and HGK/E1454_IADE are DFS links to
  # \\fsemu14.edu.ds.fhnw.ch\e_14_data31$ (an EMC, 10.51.8.33), so the folder
    #   the links name — E1430_IDCE/E1430_IDCE_Bachelor_2026, E1454_IADE/... — is
  #   a subfolder *here*, not under /mnt/fhnw:
  #
  #   /mnt/fhnw-hgk/E1430_IDCE/E1430_IDCE_Bachelor_2026
  fileSystems."/mnt/fhnw-hgk" = {
    device = "//fsemu14.edu.ds.fhnw.ch/e_14_data31$";
    fsType = "cifs";
    options = commonOptions;
  };
}
