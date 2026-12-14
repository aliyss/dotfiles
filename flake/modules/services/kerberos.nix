{...}: {
  # Kerberos client for the AD-integrated campus services (FHNW file shares and
  # printers). This is the piece the FHNW-managed Windows/macOS machines get for
  # free by being domain-joined: an AD identity the SMB client can simply
  # present, instead of a login dialog on every mount.
  #
  # The VPN only provides the *route* to the server. What actually silences
  # gvfs's password prompt is a ticket from `kinit` — home-manager/apps/smb.nix
  # wraps that as `smb -k <site>` — because libsmbclient, gvfsd-smb's backend,
  # picks it up from the credential cache and logs in with it.
  #
  # Only the realm (and its DNS mapping) has to be configured. The KDCs are
  # found through DNS SRV records, which the VPN's DNS pushes; verified over the
  # VPN for the FHNW forest, whose root is ds.fhnw.ch and whose AD domain for
  # the file servers is the child edu.ds.fhnw.ch. Those two are the only FHNW
  # realms with KDCs — students.fhnw.ch, fhnw.ch and edu.fhnw.ch have no SRV
  # records, and `students.fhnw.ch` is only a UPN suffix of accounts in EDU:
  #
  #   _kerberos._tcp.edu.ds.fhnw.ch -> dserv111/dserv112/dsera114.edu.ds.fhnw.ch
  #   _kerberos._tcp.ds.fhnw.ch     -> dsrrv111/dsrrv112/dsrra114.ds.fhnw.ch
  #
  # Site config normally lives in ~/Documents/<thing>/.env rather than in the
  # repo, but /etc/krb5.conf is system-wide and must exist before any daemon
  # starts, so — like the `fhnw` service entry in modules/core/networking.nix —
  # the FHNW realm belongs here.
  security.krb5 = {
    # Writes the settings below to /etc/krb5.conf and puts the krb5 client
    # (kinit/klist/kdestroy) in systemPackages.
    enable = true;
    settings = {
      libdefaults = {
        default_realm = "EDU.DS.FHNW.CH";

        # Find the KDCs through the SRV records above ...
        dns_lookup_kdc = true;
        # ... but not the realm: AD publishes no _kerberos.<domain> TXT records
        # (NXDOMAIN for both edu.ds.fhnw.ch and ds.fhnw.ch), so the realm has to
        # come from default_realm and the [domain_realm] table below.
        dns_lookup_realm = false;

        # Never let reverse DNS decide which realm a host belongs to.
        rdns = false;

        # fs.edu.ds.fhnw.ch is a CNAME for fserv113.edu.ds.fhnw.ch, and the
        # computer account's cifs/ SPN belongs to the real host. `fallback`
        # requests the name as given and only canonicalizes when that SPN is
        # missing, so both spellings work. (Upstream's default, `true`, would
        # canonicalize up front and never try the alias.)
        dns_canonicalize_hostname = "fallback";

        forwardable = true;

        # One fixed, uid-scoped cache. `kinit` from a shell and the D-Bus
        # activated gvfsd-smb have to agree on where the ticket lives, and this
        # way KRB5CCNAME never has to be imported into the user manager. The
        # compiled-in default would be /tmp/krb5cc_1000.
        default_ccache_name = "FILE:/run/user/%{uid}/krb5cc";
      };

      # Samba resolves the *server name* to a realm through this table, which is
      # what lets it ask for cifs/fserv113.edu.ds.fhnw.ch@EDU.DS.FHNW.CH.
      # The forest has two domains, and each host name belongs to its own: the
      # file/print servers live in the child edu.ds.fhnw.ch, while the root's own
      # hosts (dsrrv111.ds.fhnw.ch …) are in DS.FHNW.CH. A name is matched
      # against the longest suffix, so edu.ds.fhnw.ch wins over ds.fhnw.ch.
      domain_realm = {
        "edu.ds.fhnw.ch" = "EDU.DS.FHNW.CH";
        ".edu.ds.fhnw.ch" = "EDU.DS.FHNW.CH";
        "ds.fhnw.ch" = "DS.FHNW.CH";
        ".ds.fhnw.ch" = "DS.FHNW.CH";
      };
    };
  };
}
