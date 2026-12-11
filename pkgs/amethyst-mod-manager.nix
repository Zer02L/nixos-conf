{ lib
, stdenv
, fetchurl
, fetchgit
, fetchFromGitHub
, dockerTools
, makeWrapper
, python3
, sources ? import ../_sources/generated.nix { inherit fetchgit fetchurl fetchFromGitHub dockerTools; }
}:

let
  inherit (sources.amethyst-mod-manager) pname version src;

  # Prebuilt static dwarfs tools — provides `dwarfsextract` for unpacking the
  # DwarFS-based AppImage without compiling the whole dwarfs package.
  dwarfsTools = fetchurl {
    url = "https://github.com/mhx/dwarfs/releases/download/v0.15.8/dwarfs-universal-0.15.8-Linux-x86_64";
    sha256 = "sha256-PqL9K4HTgpB0sByWbwuSFCp6/zQQT/hzBZqmhfY1/YQ=";
    executable = true;
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [
    makeWrapper
    python3
  ];

  dontUnpack = true;
  dontStrip = true;
  dontPatchELF = true;

  installPhase = ''
        runHook preInstall

        mkdir -p $out/opt/amethyst-mod-manager
        ${dwarfsTools} --tool=dwarfsextract -i $src -o $out/opt/amethyst-mod-manager

        deploy_dir="$out/opt/amethyst-mod-manager/share/amethyst-mod-manager/Utils/deployment"
        chmod u+w "$deploy_dir/root.py" "$deploy_dir/shared.py"
        python3 -B - "$out/opt/amethyst-mod-manager/share/amethyst-mod-manager" <<'PYEOF'
    import ast
    import sys
    from pathlib import Path

    root_dir = Path(sys.argv[1])

    def patch_exact(rel_path: str, old: str, new: str) -> None:
        path = root_dir / rel_path
        text = path.read_text(encoding="utf-8")
        count = text.count(old)
        assert count == 1, f"{rel_path}: expected 1 match, found {count}"
        updated = text.replace(old, new, 1)
        ast.parse(updated, filename=str(path))
        path.write_text(updated, encoding="utf-8")

    # Patch A: never rmtree non-empty created_dirs during root restore.
    patch_exact(
        "Utils/deployment/root.py",
        """    # Wipe entire top-level directories we freshly created - removes any
        # game-generated files written into them after deploy.
        for dir_name in created_dirs:
            if ".." in dir_name or "/" in dir_name or "\\\\" in dir_name:
                _log(f"  SKIP: path traversal blocked - {dir_name}/")
                continue
            d = game_root / dir_name
            if not _path_under_root(d, game_root):
                _log(f"  SKIP: path traversal blocked - {dir_name}/")
                continue
            if d.is_dir():
                shutil.rmtree(d, ignore_errors=True)
                _log(f"  Removed created directory {dir_name}/")""",
        """    # Prune only empty directories under top-level dirs we created - never
        # rmtree non-empty dirs, because Steam updates/verifies can populate them
        # with vanilla game files after deploy.
        for dir_name in created_dirs:
            if ".." in dir_name or "/" in dir_name or "\\\\" in dir_name:
                _log(f"  SKIP: path traversal blocked - {dir_name}/")
                continue
            d = game_root / dir_name
            if not _path_under_root(d, game_root):
                _log(f"  SKIP: path traversal blocked - {dir_name}/")
                continue
            if d.is_dir() and not d.is_symlink():
                for _walk_root, _walk_dirs, _walk_files in os.walk(d, topdown=False):
                    try:
                        os.rmdir(_walk_root)
                    except OSError:
                        pass
                if not d.exists():
                    _log(f"  Removed empty created directory {dir_name}/")
                else:
                    _log(f"  SKIP: created directory {dir_name}/ is not empty - leaving untouched.")""",
    )

    # Patch B: refuse to sweep large updates/verifies out of game_root as runtime files.
    patch_exact(
        "Utils/deployment/shared.py",
        """    _MIN_FILES_FOR_CHECK = 20
        _MIN_OVERLAP = 0.10
        if (total_files >= _MIN_FILES_FOR_CHECK
                and matched_known / total_files < _MIN_OVERLAP):
            _log(
                "  WARN: deploy snapshot does not match the current game folder "
                f"({matched_known}/{total_files} files known) - the game path or "
                "sub-folder setting may have changed since deploy. Skipping "
                "runtime-file move to avoid wiping the game folder into overwrite/. "
                "Restore from a matching configuration if mod files remain."
            )
            return 0""",
        """    _MIN_FILES_FOR_CHECK = 20
        _MIN_OVERLAP = 0.10
        if (total_files >= _MIN_FILES_FOR_CHECK
                and matched_known / total_files < _MIN_OVERLAP):
            _log(
                "  WARN: deploy snapshot does not match the current game folder "
                f"({matched_known}/{total_files} files known) - the game path or "
                "sub-folder setting may have changed since deploy. Skipping "
                "runtime-file move to avoid wiping the game folder into overwrite/. "
                "Restore from a matching configuration if mod files remain."
            )
            return 0

        # Guard against Steam game updates / file verifications being misclassified
        # as runtime-generated files when overlap stays >= 10% (e.g. an update
        # adding thousands of files or gigabytes of bundles to a large game root).
        _MAX_RUNTIME_FILES = 500
        _MAX_RUNTIME_BYTES = 512 * 1024 * 1024  # 512 MiB
        _effective_candidates = [
            rel for rel in candidate_rels
            if not (restore_whitelist is not None
                    and restore_whitelist(rel.replace("\\\\", "/").lower()))
        ]
        if len(_effective_candidates) > _MAX_RUNTIME_FILES:
            _log(
                f"  WARN: refusing to move {len(_effective_candidates)} unexpected "
                f"file(s) out of the game folder (limit {_MAX_RUNTIME_FILES}) - "
                "looks like a game update or Steam verify rather than "
                "runtime-generated files. Skipping runtime-file move to protect "
                "the game installation."
            )
            return 0
        _candidate_bytes = 0
        for _rel in _effective_candidates:
            try:
                _candidate_bytes += os.lstat(game_root_str + "/" + _rel).st_size
            except OSError:
                pass
            if _candidate_bytes > _MAX_RUNTIME_BYTES:
                _log(
                    f"  WARN: refusing to move {len(_effective_candidates)} "
                    f"unexpected file(s) (> {_MAX_RUNTIME_BYTES // (1024 * 1024)} MiB) "
                    "out of the game folder - looks like a game update or Steam "
                    "verify rather than runtime-generated files. Skipping "
                    "runtime-file move to protect the game installation."
                )
                return 0""",
    )
    PYEOF


        mkdir -p $out/bin $out/share/applications $out/share/icons/hicolor/256x256/apps $out/share/pixmaps

        # Symlink / wrap executable
        makeWrapper $out/opt/amethyst-mod-manager/AppRun $out/bin/amethyst-mod-manager \
          --argv0 amethyst-mod-manager

        ln -s amethyst-mod-manager $out/bin/amethyst
        ln -s amethyst-mod-manager $out/bin/mod-manager

        # Install desktop entry
        if [ -f "$out/opt/amethyst-mod-manager/mod-manager.desktop" ]; then
          cp "$out/opt/amethyst-mod-manager/mod-manager.desktop" "$out/share/applications/amethyst-mod-manager.desktop"
        elif [ -f "$out/opt/amethyst-mod-manager/amethyst-mod-manager.desktop" ]; then
          cp "$out/opt/amethyst-mod-manager/amethyst-mod-manager.desktop" "$out/share/applications/amethyst-mod-manager.desktop"
        fi

        # Ensure Exec points to amethyst-mod-manager and add protocol handlers
        substituteInPlace $out/share/applications/amethyst-mod-manager.desktop \
          --replace-quiet 'Exec=mod-manager %u' 'Exec=amethyst-mod-manager %u' \
          --replace-quiet 'Icon=mod-manager' 'Icon=amethyst-mod-manager' || true

        # Add MimeType handlers for Nexus (nxm), Thunderstore (ror2mm), and generic (modl)
        if ! grep -q 'MimeType=' $out/share/applications/amethyst-mod-manager.desktop; then
          echo "MimeType=x-scheme-handler/nxm;x-scheme-handler/ror2mm;x-scheme-handler/modl;" >> $out/share/applications/amethyst-mod-manager.desktop
        fi

        # Install icons
        for icon in "$out/opt/amethyst-mod-manager"/mod-manager.png "$out/opt/amethyst-mod-manager"/.DirIcon; do
          if [ -f "$icon" ]; then
            cp "$icon" $out/share/pixmaps/amethyst-mod-manager.png
            cp "$icon" $out/share/icons/hicolor/256x256/apps/amethyst-mod-manager.png
            break
          fi
        done

        runHook postInstall
  '';

  meta = with lib; {
    description = "Mod manager for Linux and Steam Deck";
    homepage = "https://github.com/ChrisDKN/Amethyst-Mod-Manager";
    license = licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "amethyst-mod-manager";
  };
}
