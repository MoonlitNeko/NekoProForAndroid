# LxBox bootstrap

This repo starts as an empty shell. The bootstrap workflow
(`.github/workflows/bootstrap.yml`) does the one-time import:

1. `bootstrap/import.sh` clones OwnBox upstream at a pinned commit,
   imports the tree (excluding `.github`, since workflow files cannot be
   pushed with `GITHUB_TOKEN`), and applies the LxBox patches:
   sing-box-lx core (`v1.15.0-lx.1-rc.8`), `with_xhttp`, app name LxBox,
   version 26.12.13-preview, LxBox README.
2. The workflow commits and pushes the imported tree.
3. `bootstrap/build.sh` builds libcore + the preview APK, signs it
   (repo secrets if configured, otherwise an ephemeral CI keystore),
   uploads the APK artifact and publishes a prerelease.

After bootstrap, add `.github/workflows/preview.yml` (patched OwnBox
preview workflow) through the GitHub web UI for regular CI builds, and
configure `KEYSTORE_BASE64` / `KEYSTORE_PASS` / `ALIAS_NAME` /
`ALIAS_PASS` secrets for a stable signing signature.
