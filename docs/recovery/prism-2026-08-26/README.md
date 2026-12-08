# Prism dependency-upgrade recovery evidence

These secrets-free artifacts preserve the exact pre-upgrade state used by the
Prism product-convergence build on 2026-08-26.

- `gstack/` contains the prior HEAD/status, the audited 52-file prefix-only
  patch, its zero-context grammar form, and the recorded checksum.
- `compound-engineering/installed_plugins.before.json` contains the pre-upgrade
  Claude plugin registry metadata for the former 3.20.0 registration.

The artifacts were copied from the build's temporary staging directories
before final convergence so a reboot or `/tmp` cleanup cannot erase the
rollback record. They contain no credentials or prompt/source content.
