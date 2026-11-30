# nixos-conf

## Purpose

Personal NixOS and Home Manager configuration managed via Nix Flakes, `flake-parts`, `disko`, and `nvfetcher`.
Designed for multi-host scalability (desktop workstations, servers/VPS, laptops).

## Architecture

- **`flake.nix`**: Flake entrypoint using `flake-parts`.
- **`parts/`**: Flake modular components (`nixos.nix`, `home.nix`, `packages.nix`, `checks.nix`, `devshell.nix`, `formatter.nix`).
- **`profiles/`**: System roles (core, server, desktop, workstation), hardware profiles (`hardware/`), and workload mixins (`mixins/`).
- **`hosts/`**: Host-specific definitions (hardware configuration, disk layouts via disko, host-specific services).
- **`modules/`**: Discrete system-level NixOS modules (services, programs, hardware, networking, desktop, users).
- **`home/`**: Home Manager configuration and user profiles.
- **`dotfiles/`**: Live configuration files for shells, editors, terminal emulators symlinked via `mkOutOfStoreSymlink`.
- **`pkgs/`**: Custom packages managed with `nvfetcher` and unified overlay.
- **`docs/`**: Operational documentation, guides, and runbooks.
- **`scripts/`**: Utility maintenance and daemon-interaction scripts.

## Key Contracts

1. **Host Immutability**: All machines import a profile from `profiles/` plus their own hardware and storage config.
2. **Evaluation Purity**: Flake outputs must evaluate without side effects (`nix eval .#nixosConfigurations.<host>.config.system.build.toplevel`).
3. **Secrets Management**: Sensitive data is encrypted with `sops-nix` in `secrets.yaml` and loaded via systemd units.
4. **Package Updates**: External packages tracked via `nvfetcher.toml` and compiled in `_sources/`.

## Interaction & Review Protocols

1. **Spec-First on Structural Changes**:
   - For non-trivial modifications (adding host profiles, modifying disk schemes via `disko`, redesigning network/firewall, changing `sops-nix` secret patterns, or major refactorings), do NOT jump directly into editing `.nix` files.
   - Formulate and present a brief architectural plan (affected modules, trade-offs, rollback strategy) and obtain user confirmation before writing code.

2. **Goldfish Documentation Verification**:
   - When creating or significantly updating operational runbooks, guides, or troubleshooting procedures in `docs/`, spawn an isolated subagent with zero conversational context.
   - Task the subagent with reviewing the guide strictly on its self-containment: identifying ambiguous commands, hidden prerequisites, missing failure recovery steps, or implicit assumptions.

3. **Nix Formatter Protocol (`nix fmt`)**:
   - `nixpkgs-fmt` interprets zero arguments as an instruction to format `stdin`, causing bare `nix fmt` to hang indefinitely waiting for input.
   - Always invoke formatting with explicit target paths: `nix fmt -- .` (or `nix run nixpkgs#nixpkgs-fmt <path>`).
   - The formatter in `parts/formatter.nix` wraps `nixpkgs-fmt` to default to `.` if no arguments are passed, preventing accidental deadlocks.

4. **Tauri / WebKitGTK AppImage Packaging (`mkTauriAppImage`)**:
   - NEVER package Tauri/WebKitGTK AppImages (`libwebkit2gtk-4.1.so.0`) with `appimageTools.wrapType2`. Bundled Ubuntu WebKitGTK blacklists NVIDIA DMABUF and forces `GDK_BACKEND=x11`, causing severe CPU software-rendering lag.
   - Always use `mkTauriAppImage` (`pkgs/mkTauriAppImage.nix`) to link natively against NixOS `webkitgtk_4_1` and `gtk3` (see `pkgs/AGENTS.md`).
   - Verified automatically via `parts/checks.nix` (`appimage-policy`, `no-bundled-webkit-appimages`) and the repo-scoped `pre-commit` guard in `home/common/git-hooks.nix`.

