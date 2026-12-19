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

        share_dir="$out/opt/amethyst-mod-manager/share/amethyst-mod-manager"
        chmod u+w \
          "$share_dir/Utils/deployment/root.py" \
          "$share_dir/Utils/deployment/shared.py" \
          "$share_dir/app_bootstrap.py" \
          "$share_dir/Nexus/nxm_handler.py" \
          "$share_dir/Utils/config_paths.py"
        python3 -B - "$share_dir" "$out/bin/amethyst-mod-manager" <<'PYEOF'
    import ast
    import sys
    from pathlib import Path

    root_dir = Path(sys.argv[1])
    wrapper_bin = sys.argv[2]
    wrapper_literal = repr(wrapper_bin)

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

    # Patch C: fall back to the _vendor dir next to app_bootstrap.py when APPDIR
    # is unset so direct python3 invocations never fail with ModuleNotFoundError.
    patch_exact(
        "app_bootstrap.py",
        """    # When running inside the current AppImage, add the bundled _vendor dir
        # so we can find Pillow / other deps. The launcher used to do this via
        # PYTHONPATH, which leaked into child shells.
        if os.environ.get("APPDIR"):
            vendor = Path(os.environ["APPDIR"]) / "share" / "amethyst-mod-manager" / "_vendor"
            if vendor.is_dir() and str(vendor) not in sys.path:
                sys.path.insert(0, str(vendor))
                diagnostics.append(f"Startup paths: using bundled vendor directory: {vendor}")""",
        """    # Always locate the bundled _vendor dir (prefer $APPDIR when valid, else
        # fall back beside app_bootstrap.py) so direct python3 invocations outside
        # AppRun never fail with ModuleNotFoundError (e.g. msgpack).
        vendor = (
            Path(os.environ["APPDIR"]) / "share" / "amethyst-mod-manager" / "_vendor"
            if os.environ.get("APPDIR")
            else src / "_vendor"
        )
        if not vendor.is_dir():
            vendor = src / "_vendor"
        if vendor.is_dir() and str(vendor) not in sys.path:
            sys.path.insert(0, str(vendor))
            diagnostics.append(f"Startup paths: using bundled vendor directory: {vendor}")""",
    )

    # Patch D: register desktop protocol handlers (nxm, ror2mm, gale, wabbajack,
    # modl, plugin protocols) via the AppRun wrapper rather than bare python3.
    patch_exact(
        "Nexus/nxm_handler.py",
        """        appimage = os.environ.get("APPIMAGE")
            if appimage:
                return f'{cls._quote_if_needed(appimage)} --nxm %u'

            # Running from source - use python + gui.py
            script = str(Path(sys.argv[0]).resolve())
            exe = sys.executable
            return f'{cls._quote_if_needed(exe)} {cls._quote_if_needed(script)} --nxm %u'""",
        f"""        appimage = os.environ.get("APPIMAGE")
            if appimage:
                return f'{{cls._quote_if_needed(appimage)}} --nxm %u'

            # Nix extracted AppImage: run via the AppRun wrapper instead of bare
            # python3 + run_qt.py. Prefer the profile symlink on PATH when it
            # resolves to this derivation so .desktop entries survive rebuilds/GC.
            import shutil
            nix_wrapper = {wrapper_literal}
            which_wrapper = shutil.which("amethyst-mod-manager")
            if which_wrapper:
                try:
                    if Path(which_wrapper).resolve() == Path(nix_wrapper).resolve():
                        nix_wrapper = which_wrapper
                except OSError:
                    pass
            if Path(nix_wrapper).is_file():
                return f'{{cls._quote_if_needed(nix_wrapper)}} --nxm %u'

            # Running from source - use python + gui.py
            script = str(Path(sys.argv[0]).resolve())
            exe = sys.executable
            return f'{{cls._quote_if_needed(exe)}} {{cls._quote_if_needed(script)}} --nxm %u'""",
    )

    # Patch E: launch Steam Launch Options / CLI commands via the AppRun wrapper.
    patch_exact(
        "Utils/config_paths.py",
        """    if appimage and appdir and here.startswith(str(Path(appdir).resolve())):
            # The AppImage wrapper dispatches on the subcommand name itself (see
            # src/appimage/PKGBUILD) - anything it does not recognise starts the
            # GUI, so "launch" has to stay in that case list.
            return [appimage]

        cli_py = Path(__file__).resolve().parent.parent / "cli.py"
        return [sys.executable, str(cli_py)]""",
        f"""    if appimage and appdir and here.startswith(str(Path(appdir).resolve())):
            # The AppImage wrapper dispatches on the subcommand name itself (see
            # src/appimage/PKGBUILD) - anything it does not recognise starts the
            # GUI, so "launch" has to stay in that case list.
            return [appimage]

        import shutil
        nix_wrapper = {wrapper_literal}
        which_wrapper = shutil.which("amethyst-mod-manager")
        if which_wrapper:
            try:
                if Path(which_wrapper).resolve() == Path(nix_wrapper).resolve():
                    nix_wrapper = which_wrapper
            except OSError:
                pass
        if Path(nix_wrapper).is_file():
            return [nix_wrapper]

        cli_py = Path(__file__).resolve().parent.parent / "cli.py"
        return [sys.executable, str(cli_py)]""",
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
