{ config
, lib
, pkgs
, pkgs-stable
, inputs
, ...
}:
let
  rustToolchain = inputs.fenix.packages.${pkgs.stdenv.hostPlatform.system}.stable.withComponents [
    "cargo"
    "clippy"
    "rust-analyzer"
    "rust-src"
    "rustc"
    "rustfmt"
  ];
in
{
  home.sessionVariables = {
    RUST_SRC_PATH = "${rustToolchain}/lib/rustlib/src/rust/library";
  };

  home.packages = with pkgs; [
    # Lua
    lua-language-server
    stylua

    # Nix
    nixd
    nixfmt
    nvfetcher

    # C++
    gcc
    gnumake

    # C# .NET
    dotnet-sdk_11

    # Python
    python3
    uv
    ruff
    pyright

    # Rust
    rustToolchain
    cargo-tauri
    cargo-fframes
    obscura

    # Go
    go
    gopls
    gotools
    golangci-lint

    # Blood
    blood
    bloodshot

    # JavaScript / TypeScript runtimes & package managers
    nodejs_26
    pnpm
    bun

    # DeepSeek Harness CLI (uses nodejs_24 where Cordis HMR works out of the box)
    (writeShellScriptBin "dsh" ''
      exec ${nodejs_24}/bin/npx -y @deepseek-ai/dsh@latest "$@"
    '')

    typescript-language-server
    pkgs-stable.vue-language-server # temporarily pinned to stable while unstable vue-language-server-3.3.14 builds with insecure pnpm-11.27.0 (CVE-2026-151531/151532)
    tailwindcss-language-server

    oxlint
    oxfmt

    # Прочее
    yaml-language-server

    # Editors
    neovim

    git
    gh
    lazygit
    jujutsu
    lazyjj

    wl-clipboard

    coreutils
    uesave

    # Code browsing
    bat
    ripgrep
    ripgrep-all

    # Ai Dev tooling
    openspec
    codebuff
    # antigravity
    # antigravity-cli

    # Dev environments
    # Temporary workaround: unstable devenv 2.4.0 fails to build against libgit2_2 (2.0.0)
    # via nixVersions.nixComponents_git; use cached pkgs-stable.devenv (2.1.2) to avoid compiling.
    pkgs-stable.devenv

    # Вместо Docker используется Podman (настроен в modules/services/podman.nix с dockerCompat и dockerSocket)
    # docker
    docker-language-server

    turso-cli # вместо sql

  ];
}
