# Mokira Homebrew tap

The casks in `Casks/` point to qualified public releases. The new Mesh and
Desktop casks are generated on the builder when their signed packages are
available. Keep existing casks intact until their replacements are qualified.

## Installation contract

Each client declares `mokiraai/tap/mokira-mesh` as a dependency. A fresh
installation gets Mesh automatically. Homebrew treats an already installed
dependency as present even when it is old. Both clients therefore also use
the Mesh components of their signed combined package during installation
and upgrade. Mesh decides whether to reuse or update existing services.
This may require administrator authorization or briefly interrupt a model.

- Code uses the package's Mesh components only. Homebrew owns the command
  link and staged CLI, so the system Code and PATH choices must be off.
- Desktop installs the app and Mesh together. Its uninstall matches only
  the app package receipt.
- Uninstalling the Mesh cask removes Homebrew's tracking. The shared
  installation and its data remain because direct installations can still
  use them. A cask receipt cannot establish exclusive ownership.

## Stage a release

Use the approved Mac builder and an exact tap commit. Use the producer's
qualified signed and notarized PKG, its independently verified SHA-256,
stable product version and immutable public URL. Use a fresh candidate
directory outside the tap. For Code, keep the qualified `code.rb` beside
the PKG and supply its digest from the release checksums.

```sh
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_DEVELOPER=1

brew ruby scripts/stage.rb -- mokira-mesh \
  "$MESH_VERSION" "$MESH_URL" "$MESH_SHA256" "$MESH_PKG" "$CANDIDATES"
brew ruby scripts/stage.rb -- mokira-desktop \
  "$DESKTOP_VERSION" "$DESKTOP_URL" "$DESKTOP_SHA256" "$DESKTOP_PKG" "$CANDIDATES"
brew ruby scripts/stage.rb -- code \
  "$CODE_VERSION" "$CODE_URL" "$CODE_SHA256" "$CODE_PKG" "$CANDIDATES" "$CODE_RB_SHA256"
```

The staging tool uses Homebrew's Ruby loader, verifies the package digest,
signer, Gatekeeper assessment and component receipts, and asks macOS Installer
to preview the actual selection without installing. It writes one candidate
under `$CANDIDATES/Casks/` and refuses to replace an existing file.
It never downloads, commits or publishes a release.

Verify each published asset against its qualified digest before promoting
the corresponding cask. Promote the standalone Mesh cask before dependent
clients. Check both installation orders on disposable Macs, including
an older installed Mesh cask, a newer direct Mesh installation, a failed
upgrade and either client's removal. Confirm that shared models, enrollment
and the other client still work. Check that normal launches never request
authorization or try to install anything.

## Offline tests

```sh
HOMEBREW_DEVELOPER=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 \
  brew ruby scripts/stage_test.rb
```

The tests use the installed Homebrew parser and dependency selection code.
Fixture packages stand in for macOS signing tools and Installer. These tests
do not establish signed installation or upgrade acceptance.
