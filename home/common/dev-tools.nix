{ config
, lib
, pkgs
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
    nil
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
    obscura

    # Go
    go
    gopls
    gotools
    golangci-lint

    # JavaScript / TypeScript runtimes & package managers
    nodejs_26
    pnpm
    bun

    # DeepSeek Harness CLI (uses nodejs_24 where Cordis HMR works out of the box)
    (writeShellScriptBin "dsh" ''
      exec ${nodejs_24}/bin/npx -y @deepseek-ai/dsh@latest "$@"
    '')

    typescript-language-server
    vue-language-server
    tailwindcss-language-server

    prettier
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
    codex
    codebuff
    # antigravity
    # antigravity-cli

    # Dev environments
    devenv

    # Вместо Docker используется Podman (настроен в modules/services/podman.nix с dockerCompat и dockerSocket)
    # docker
    docker-language-server

    turso-cli # вместо sql

  ];
}
