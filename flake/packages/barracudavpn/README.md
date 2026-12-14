# barracudavpn

Repackages the vendor `barracudavpn_<version>_amd64.deb` from
<https://dlportal.barracudanetworks.com/> for NixOS.

The `.deb` itself is **not tracked** (see `*.deb` in `.gitignore`): it is a
proprietary vendor blob. Download it, drop it next to `barracuda.nix`, and
`barracuda.nix` picks it up by name (`version` must match the file).

```sh
curl -O https://.../barracudavpn_5.3.6_amd64.deb   # vendor portal, requires login
```

Only `hosts/bequitta/programs/programs.nix` consumes this package.
