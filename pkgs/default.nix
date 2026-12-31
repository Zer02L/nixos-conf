# Overlay and centralized package registry for nixos-conf
final: prev:
let
  sources = final.callPackage ../_sources/generated.nix { };
in
{
  t3code = final.callPackage ./t3code.nix {
    inherit sources;
    sourceKey = "t3code";
  };
  t3code-nightly = final.callPackage ./t3code.nix {
    inherit sources;
    sourceKey = "t3code-nightly";
  };
  t3-cli = final.callPackage ./t3-cli.nix {
    inherit sources;
    sourceKey = "t3-cli";
  };
  t3-cli-nightly = final.callPackage ./t3-cli.nix {
    inherit sources;
    sourceKey = "t3-cli-nightly";
  };
  omp = final.callPackage ./omp.nix { inherit sources; };
  amethyst-mod-manager = final.callPackage ./amethyst-mod-manager.nix { inherit sources; };
  mkTauriAppImage = final.callPackage ./mkTauriAppImage.nix { };
  antigravity-manager = final.callPackage ./antigravity-manager.nix { inherit sources; };
  # Prebuilt binaries — nixpkgs versions fail to build in this rev (zstd-sys / aws-lc-sys)
  protonup-rs = final.callPackage ./protonup-rs.nix { inherit sources; };
  obscura = final.callPackage ./obscura.nix { inherit sources; };
  artcraft-launcher = final.callPackage ./artcraft-launcher.nix { inherit sources; };
  brave = final.callPackage ./brave.nix {
    inherit sources;
    brave = prev.brave;
  };
  brave-origin = final.callPackage ./brave-origin.nix {
    inherit sources;
    brave-origin = prev.brave-origin;
  };
  brave-browser = final.brave;
  pi-coding-agent = final.callPackage ./pi-coding-agent.nix { inherit sources; };
  pi = final.pi-coding-agent;
  creabim = final.callPackage ./creabim.nix { inherit sources; };
  kiri = final.callPackage ./kiri.nix { inherit sources; };
  opencode = final.callPackage ./opencode.nix { inherit sources; };
  orca = final.callPackage ./orca.nix { inherit sources; };
  orca-ai = final.orca;
  orca-ide = final.orca;
  skills-manager = final.callPackage ./skills-manager.nix { inherit sources; };
  pandacode = final.callPackage ./pandacode.nix { inherit sources; };
  a0lite = final.callPackage ./a0lite.nix { inherit sources; };
  a0lite-app = final.callPackage ./a0lite-app.nix { inherit sources; };
  pi-roam = final.callPackage ./pi-roam.nix { };
  ytm-rs = final.callPackage ./ytm-rs.nix { inherit sources; };
  wails3 = final.callPackage ./wails3.nix { inherit sources; };
  rscode = final.callPackage ./rscode.nix { inherit sources; };
  purpleflow = final.callPackage ./purpleflow.nix { inherit sources; };
  blood = final.callPackage ./blood.nix { inherit sources; };
  bloodshot = final.callPackage ./bloodshot.nix { inherit sources; };
  cargo-fframes = final.callPackage ./cargo-fframes.nix { inherit sources; };

  # Electron 45 removed global Buffer from sandboxed preload scripts, breaking
  # r2modman 3.2.21 (`window.node.buffer.from` -> `Buffer.from` during mod downloads).
  # Re-wrap nixpkgs' prebuilt r2modman with electron_44 to avoid a ~590 MiB source rebuild.
  r2modman = final.symlinkJoin {
    name = "${prev.r2modman.pname}-${prev.r2modman.version}";
    paths = [ prev.r2modman ];
    nativeBuildInputs = [ final.makeWrapper ];
    postBuild = ''
      rm "$out/bin/r2modman"
      makeWrapper '${final.lib.getExe final.electron_44}' "$out/bin/r2modman" \
        --inherit-argv0 \
        --add-flags "${prev.r2modman}/share/r2modman" \
        --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}"
    '';
    inherit (prev.r2modman) meta;
  };

  # Electron 43.7+/44.4+/45 passes `details.frame === undefined` for Web Worker
  # requests in `webRequest.onBeforeRequest`, causing Obsidian's `app://` handler
  # to throw `TypeError: Cannot read properties of undefined (reading 'origin')`
  # and stall `worker.js` (breaking MetadataCache indexing and `renameFile`).
  obsidian = final.symlinkJoin {
    name = "${prev.obsidian.pname}-${prev.obsidian.version}";
    paths = [ prev.obsidian ];
    nativeBuildInputs = [ final.asar ];
    postBuild = ''
      if [ -L "$out/bin" ]; then
        rm "$out/bin"
        mkdir -p "$out/bin"
        ln -s "${prev.obsidian}/bin/obsidian-cli" "$out/bin/obsidian-cli"
      else
        rm "$out/bin/obsidian"
      fi
      substitute "${prev.obsidian}/bin/obsidian" "$out/bin/obsidian" \
        --replace-fail "${prev.obsidian}" "$out"
      chmod +x "$out/bin/obsidian"

      if [ -L "$out/share" ]; then
        rm "$out/share"
        mkdir -p "$out/share"
        for item in "${prev.obsidian}"/share/*; do
          name="$(basename "$item")"
          if [ "$name" != "obsidian" ]; then
            ln -s "$item" "$out/share/$name"
          fi
        done
      else
        rm -rf "$out/share/obsidian"
      fi
      mkdir -p "$out/share/obsidian"

      # Copy obsidian.asar as a regular file; Electron 45 fails with EINVAL on a symlink.
      cp "${prev.obsidian}/share/obsidian/obsidian.asar" "$out/share/obsidian/obsidian.asar"

      asar extract "${prev.obsidian}/share/obsidian/app.asar" app-src
      patch_js="$(cat <<'EOF'
      remote.initialize();

      // Workaround for Electron 43.7+/44.4+/45: Web Worker requests arrive in
      // webRequest.onBeforeRequest with details.frame === undefined.
      app.whenReady().then(() => {
        const webRequest = electron.session.defaultSession.webRequest;
        const origOnBeforeRequest = webRequest.onBeforeRequest.bind(webRequest);
        webRequest.onBeforeRequest = function (...args) {
          const listenerIdx = typeof args[0] === "function" ? 0 : 1;
          const listener = args[listenerIdx];
          if (typeof listener === "function") {
            args[listenerIdx] = (details, callback) => {
              if (!details.frame) {
                return listener(
                  Object.create(details, {
                    frame: { value: { origin: details.initiatorOrigin || "null", top: null }, enumerable: true },
                  }),
                  callback
                );
              }
              return listener(details, callback);
            };
          }
          return origOnBeforeRequest(...args);
        };
      });
      EOF
      )"
      substituteInPlace app-src/main.js \
        --replace-fail "remote.initialize();" "$patch_js"
      asar pack app-src "$out/share/obsidian/app.asar"
      chmod 444 "$out/share/obsidian/app.asar" "$out/share/obsidian/obsidian.asar"
    '';
    inherit (prev.obsidian) meta passthru;
  };
}
