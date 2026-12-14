# barracudavpn

Repackages the vendor `barracudavpn_<version>_amd64.deb` from
<https://dlportal.barracudanetworks.com/> for NixOS.

The `.deb` itself is **not tracked** (see `*.deb` in `.gitignore`): it is a
proprietary vendor blob. It must also stay **outside this repo**: a gitignored
file is not part of the flake source, so a `.deb` that sits next to
`barracuda.nix` never reaches the build (`dpkg-deb: error: failed to read
archive ... No such file or directory`).

Keep the file in `~/Downloads/vpn/` and download it there:

```sh
cd ~/Downloads/vpn
curl -O https://.../barracudavpn_5.3.6_amd64.deb   # vendor portal, requires login
```

`hosts/bequitta/programs/programs.nix` reads that folder by absolute path and
takes the newest `barracudavpn_*_amd64.deb` it finds; the version in the file
name becomes the package version. No file there means the package and the
program are skipped, so a clean checkout still builds.

Only `hosts/bequitta/programs/programs.nix` consumes this package.
