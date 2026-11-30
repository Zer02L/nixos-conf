# pkgs/

## Purpose

Custom Nix packages and unified overlay (`pkgs/default.nix`) backed by `nvfetcher` (`nvfetcher.toml`, `_sources/generated.nix`) and exported through `parts/packages.nix`.

## Ownership

All package definitions and builders under `pkgs/` are owned by the system owner (zerg).

## Local Contracts

- **Tauri / WebKitGTK AppImages MUST use `mkTauriAppImage`** ([`pkgs/mkTauriAppImage.nix`](./mkTauriAppImage.nix)):
  - NEVER package Tauri/WebKitGTK AppImages with `appimageTools.wrapType2`. Bundled Ubuntu `libwebkit2gtk-4.1.so.0` disables DMABUF on NVIDIA and `linuxdeploy-plugin-gtk.sh` forces `GDK_BACKEND=x11` (XWayland), falling back to 100% CPU software rendering.
  - `mkTauriAppImage` extracts the AppImage and links executables natively against NixOS `webkitgtk_4_1`, `gtk3`, `wrapGAppsHook3`, and `autoPatchelfHook` (enabling native Wayland + NVIDIA DMABUF/GPU compositing + host `xdg-open`).
- **Electron / non-WebKitGTK AppImages** (`t3code`, `orca`, `wfhelper`, `artcraft-launcher`) may use `appimageTools.wrapType2` (or DwarFS extraction for `amethyst-mod-manager`).
- **NEVER use `postExtract` on `appimageContents` with `appimageTools.wrapType2`**: `wrapType2` receives `src`, not `appimageContents`, so `postExtract` edits are dead code at runtime.
- **Inspect AppImage contents before writing a derivation**: extract or list contents (`unsquashfs` / `appimageTools.extract`) to verify whether it bundles `libwebkit2gtk-4.1.so.0` (Tauri) vs `resources/app.asar` (Electron) vs static/other binaries.
- Register every new package in `pkgs/default.nix` and expose derivations in `parts/packages.nix`. Keep builder functions like `mkTauriAppImage` in `pkgs/default.nix` ONLY (not in `parts/packages.nix`).

## Work Guidance

- Adding a new Tauri/WebKitGTK AppImage:
  1. Add source entry in `nvfetcher.toml` and update `_sources/`.
  2. Inspect extracted binary dependencies with `readelf -d "$extracted/usr/bin/<bin>" | grep NEEDED` and check for extra helper binaries (`extraBins`) or resource dirs under `usr/lib/` (`resourceDirs`).
  3. Create `pkgs/<name>.nix` calling `mkTauriAppImage` with any extra `NEEDED` libraries in `extraBuildInputs` (e.g. `alsa-lib`, `blas`, `xz`, `zlib`).
  4. Check runtime GPU rendering (`nvidia-smi`): some Tauri binaries hardcode Wayland/DMABUF fallbacks or FHS `/usr/lib` tray probes (like `antigravity-tools`). Pass overrides via `extraWrapperArgs` (`--set-default`) when needed.
  5. Register `<name>` in `pkgs/default.nix` and `parts/packages.nix`.

## Verification

```bash
nix fmt -- pkgs/<pkg>.nix
nix build .#<pkg> --no-link
nix build .#checks.x86_64-linux.appimage-policy .#checks.x86_64-linux.no-bundled-webkit-appimages --no-link
```

For GUI WebKitGTK apps on workstation `zerg`, also verify `WebKitWebProcess` appears in `nvidia-smi` (GPU compositing active) and is not pinning a CPU core.
