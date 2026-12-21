# Native Valent Debian packages for Mobian (ARM64)

Unofficial, standalone Debian packaging and GitHub Actions workflow. No
Flatpak, host changes, or Phosh source modifications are required to build.

**Status:** source analysis and static checks only; an actual Debian sid
ARM64 build and clean-container install have not been run yet. Do not
treat the candidate artifacts as verified before the CI jobs pass.

## Build on GitHub

1. Create an empty **public** GitHub repository (suggested: valent-debian).
   Standard ARM64 GitHub-hosted runners are available for public repositories.
2. Extract this archive and commit the contents of the valent-debian directory
   to the repository root (include the hidden .github directory).
3. Open Actions > Build Valent for Mobian ARM64 > Run workflow.
4. After both jobs succeed, download the **valent-mobian-arm64** artifact.
   The candidate-arm64-unverified artifact is for CI staging, not installation.
5. Unzip the final artifact. Check its SHA256SUMS and review the source and
   build-info.txt. The source package is included for rebuilding and licensing.

The workflow runs natively on ubuntu-24.04-arm, exclusively inside Debian sid
containers. It installs dependencies from Debian, builds from a pinned
upstream Git revision, and uses a separate clean container to test the .deb
installation, C header/linker use and Python GObject introspection.
It does not create GitHub Releases, modify the runner host, or touch your phone.

## Example install on Mobian sid (only when CI succeeds)

    sha256sum -c SHA256SUMS
    sudo apt install --simulate ./valent_*_arm64.deb ./libvalent-1-0_*_arm64.deb

Review the simulation: if it proposes removals of Phosh or critical packages,
or large upgrades, stop. Debian sid is rolling and a newer build's dependencies
may not yet be present on your Mobian system. Do not add a different Debian
suite or force dependencies.

If the simulation is satisfactory:

    sudo apt install ./valent_*_arm64.deb ./libvalent-1-0_*_arm64.deb
    valent

For native plugin development as well:

    sudo apt install ./libvalent-dev_*_arm64.deb ./gir1.2-valent-1_*_arm64.deb
    pkg-config --modversion libvalent-1

Application, library, headers and introspection packages use the same build
version. Native installation uses upstream desktop, D-Bus activation, and XDG
autostart files. Upstream's autostart starts its background application at
login. If another KDE Connect server is running, do not run both simultaneously.

## Source review

- Upstream: https://github.com/andyholmes/valent
- Pinned revision: see upstream-ref (df82168bc37ad1ec700c66b0f0f5dfd7a07be485).
- Upstream version examined: 1.0.0.alpha.50 (alpha, unstable API).
- Application ID: ca.andyholmes.Valent.
- API/Pkg-config: libvalent-1; SONAME libvalent-1.so.0.
- Debian RFP: https://bugs.debian.org/1073792. Matthias Geiger stated in March
  2025 that local packaging existed. An older public reference points to
  https://salsa.debian.org/werdahias/valent-wip/ (unable to retrieve its control
  file during review). This project is independently written, not an official
  Debian package or a port of that uninspected packaging.

Reviewed upstream files: meson.build, meson.options, src/meson.build,
src/libvalent/meson.build, individual plugin meson.build files,
data/meson.build, .gitmodules, and data desktop/service templates.

## Dependency mapping

| Upstream dependency | Minimum | Debian build package |
| --- | --- | --- |
| Meson | 1.1 | meson |
| GLib / GIO | 2.84 | libglib2.0-dev |
| GnuTLS | 3.1.3 | libgnutls28-dev |
| JSON-GLib | 1.6 | libjson-glib-dev |
| libdex-1 | 1.0 | libdex-dev |
| libpeas-2 | 2.0 | libpeas-2-dev |
| libportal | 0.9 | libportal-dev |
| tracker-sparql-3.0 | 3.0 | libtracker-sparql-3.0-dev |
| libebook-1.2 | 3.48 | libebook1.2-dev |
| phonenumber | unspecified | libphonenumber-dev |
| GTK4 | 4.15.2 | libgtk-4-dev |
| libadwaita | 1.6 | libadwaita-1-dev |
| glycin-2 | 2.0.1 | libglycin-2-dev |
| libportal-gtk4 | 0.9 | libportal-gtk4-dev |
| libei-1.0 | 1.3 | libei-dev |
| xkbcommon | 1.0 | libxkbcommon-dev |
| GStreamer | 1.16 | libgstreamer1.0-dev |
| PipeWire | 1.0 | libpipewire-0.3-dev |
| PulseAudio / libgvc | submodule | libpulse-dev |
| GIR | enabled | dh-sequence-gir, gobject-introspection |

Debian's TinySPARQL legacy compatibility package is required because this
upstream revision uses tracker-sparql-3.0 and Tracker-3.0 GIR, not the renamed
pkg-config and GIR interfaces. Debian package names are listed explicitly
with upstream minimums; APT and Meson enforce actual availability at build
time. ELF runtime dependencies are generated using debhelper/dpkg-shlibdeps.
GIR dependencies are generated using dh_girepository. The development package
explicitly installs the pkg-config public/private dependency headers.
GStreamer plugins and service/backend packages are explicit runtime
dependencies/recommendations where dynamic dependencies cannot be inferred.

## Package outputs

- valent: executable, translations, desktop integration and D-Bus service.
- libvalent-1-0: versioned shared library and upstream schemas.
- libvalent-dev: C headers, unversioned linker symlink, pkg-config and GIR XML.
- gir1.2-valent-1: compiled typelib.
- Source (.dsc, orig and Debian tarballs), .changes, .buildinfo, SHA256SUMS.

All upstream device plugins stay enabled. PulseAudio support uses upstream's
pinned libgnome-volume-control submodule. Vala bindings, API documentation,
upstream unit/fuzz tests and separate debug packages are intentionally disabled
for the first build. C header and introspection smoke tests are provided.
The smoke tests do not verify actual Android pairing, clipboard, notifications,
remote input, or Phosh integration; these need on-device tests. Portal support
depends on the compositor/backend. No Phosh plugin is included yet.

## Updating upstream

Change upstream-ref only after reviewing the new commit and its dependency
and ABI changes. The build refuses a version other than 1.0.0.alpha.50 to
avoid silently packaging changed library names. Debian sid is not a
reproducible snapshot; build-info records installed package versions.

Package maintainer metadata is a local placeholder, not an identity claim.
Before submitting to Debian, replace it with your maintainer identity and
complete a per-file Debian copyright/license audit and package QA.
