# PcLink — plan

PcLink is a rebranded build of RustDesk, the open-source remote desktop app.

- **Base:** RustDesk `1.5.3` (released 2026-11-09), with the `libs/hbb_common` submodule at `fae47e0`
- **License:** AGPL-3.0, inherited from RustDesk (see [License](#license))

## Targets

| Platform | Package | CPU |
|---|---|---|
| Windows 10 / 11 | installer `.exe` (optional `.msi`) | x64 |
| Debian, Ubuntu, Mint, Pop!_OS, Zorin… | `.deb` | x86_64, arm64 |
| Fedora, RHEL, Rocky, openSUSE | `.rpm` | x86_64, arm64 |
| Arch, Manjaro, EndeavourOS | `.pkg.tar.zst` | x86_64 |
| Any other distro | AppImage, Flatpak | x86_64, arm64 |

Upstream builds its Linux packages inside an **Ubuntu 18.04 container** (glibc 2.27). That is why one
binary runs on both old and new distros, and PcLink must build the same way. A build made on a new
distro, such as Ubuntu 24.04 in WSL, will not start on older distros. Use it for testing only.

Toolchain versions pinned by upstream CI (`.github/workflows/flutter-build.yml`): Rust 1.75,
Flutter 3.24.5, LLVM 15.0.6, vcpkg commit `9e593bb`.

## How the name works in RustDesk

Everything follows from `APP_NAME` in `libs/hbb_common/src/config.rs:71`. When it is anything
other than `"RustDesk"`:

- **UI text:** every translation swaps "RustDesk" for the app name at runtime (`src/lang.rs:269`).
  The 54 language files need no edits.
- **Updates:** `is_custom_client()` becomes true, which turns off RustDesk's auto-updater
  (`src/common.rs:1061`). PcLink will never download a RustDesk update over itself. PcLink
  will need its own update channel later.
- **Defaults:** a few setting defaults change for custom clients (`flutter/lib/common.dart:4027`).
- **Derived names:** the config and log folders, the IPC socket, the URL scheme (`pclink://`) and the
  Linux systemd unit name (`pclink`) are all built from the app name.

**Consequence:** the Linux code runs `systemctl enable pclink` (`src/platform/linux.rs:3017`), so
the service file, `.desktop` files and package scripts must be renamed in the same change as
`APP_NAME`. Changing only the name breaks the background service on Linux.

## Rename map

**Core**
- `libs/hbb_common/src/config.rs:71`: `APP_NAME` → `"PcLink"`. This file is inside a git
  submodule, so PcLink needs its own fork of `rustdesk/hbb_common`.
- `Cargo.toml`: `description`, `[package.metadata.winres]` (ProductName, FileDescription,
  OriginalFilename), `[package.metadata.bundle]` (name, identifier)

**Linux**
- `flutter/linux/CMakeLists.txt:7,10`: `BINARY_NAME` → `pclink`, `APPLICATION_ID`
- `res/rustdesk.service` → `pclink.service` (ExecStart, `pkill -f` pattern, PIDFile)
- `res/rustdesk.desktop`, `res/rustdesk-link.desktop` → `pclink*.desktop` (Exec, Icon,
  StartupWMClass, `x-scheme-handler/pclink`)
- `res/DEBIAN/{preinst,postinst,prerm,postrm}`: paths `/usr/share/pclink`, `/usr/bin/pclink`, unit name
- `build.py`: deb staging paths and output file names
- `res/rpm*.spec` (4 files), `res/PKGBUILD`, `res/pacman_install`, `appimage/*.yml`, `flatpak/*`

**Windows**
- `flutter/windows/CMakeLists.txt:3,7`: project name and `BINARY_NAME`
- `flutter/windows/runner/main.cpp`, `Runner.rc`: window class and title, version info
- `build.py` (`build_flutter_windows`) and `libs/portable`: installer and portable packer names
- `res/msi/*`: only needed if we ship an MSI

**Artwork:** `res/icon.ico`, `icon.png`, `32x32/64x64/128x128*.png`, `scalable.svg`, `logo.svg`, and
the Flutter assets.

**Leave as is:** the internal library name `librustdesk`, the `rustdesk_core_main` symbol,
`RUSTDESK_*` environment variables, Rust crate and module names, translations (handled at
runtime) and docs. Renaming these gains nothing visible and makes every upstream update harder.

## Keeping up with upstream

Keep the rebrand as a small set of commits on top of an upstream tag. When RustDesk ships 1.5.4,
rebase those commits onto the new tag and rebuild.

## Decisions

1. **Build setup (decided):** the GitHub fork `ethanvee/pclink` builds every package above with
   Actions (`.github/workflows/pclink-build.yml`). Pushing a `pclink-*` tag publishes a release.
2. **Server (decided 2026-12-01: both):** users either self-host the free `rustdesk-server`
   (hbbs/hbbr, kit in `selfhost/`) or pay for RustDesk Server Pro, which lights up the
   Pro features already in the client (login, address book, groups, audit). Still open: whether
   PcLink ships with a default server baked in (`RENDEZVOUS_SERVERS` and `RS_PUB_KEY`,
   `config.rs:118-119`); until then it never contacts RustDesk: it looks for a server on the same computer.
3. **Artwork (open):** a placeholder icon is in place (`pclink-dev/make-placeholder-icons.ps1`);
   real artwork, SVG preferred, still to come.
4. **App ID (decided):** `io.github.ethanvee.PcLink`.
5. **Code signing (open):** builds are unsigned, so Windows SmartScreen warns on first run.
6. **Built-in server (decided 2026-12-01):** Windows and Linux builds bundle hbbs/hbbr from
   rustdesk-server 1.1.16 (checksum-pinned in CI), and **Settings → Host server** starts and stops
   them (`flutter/lib/models/server_host_model.dart`, `desktop_setting_page_server.dart`). Still
   open: starting the server at boot without opening PcLink, and translating the tab's new strings.

## License

RustDesk is AGPL-3.0, so PcLink must be too:
- anyone who receives PcLink must be able to get its full source code
- keep RustDesk's copyright notices; add yours next to them, don't replace them
- this is not legal advice; check with someone qualified before selling or distributing widely
