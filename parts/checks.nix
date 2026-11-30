{ self, ... }:
{
  perSystem = { pkgs, ... }: {
    checks = {
      # Статическая проверка политики упаковки AppImage:
      # 1) appimageTools.wrapType2 с postExtract на appimageContents — мёртвый код.
      # 2) Tauri/WebKitGTK AppImage обязаны использовать mkTauriAppImage вместо wrapType2.
      appimage-policy = pkgs.runCommand "check-appimage-policy" { } ''
        fail=0
        for dir in ${../pkgs} ${../modules}; do
          while IFS= read -r -d "" f; do
            case "$f" in
              */mkTauriAppImage.nix) continue ;;
            esac

            stripped=$(${pkgs.gnused}/bin/sed 's/#.*//' "$f")
            if printf '%s\n' "$stripped" | ${pkgs.gnugrep}/bin/grep -q 'appimageTools\.wrapType2'; then
              if printf '%s\n' "$stripped" | ${pkgs.gnugrep}/bin/grep -q 'postExtract'; then
                echo "ERROR: $f uses appimageTools.wrapType2 together with postExtract (dead code — wrapType2 ignores appimageContents postExtract)." >&2
                fail=1
              fi
              if printf '%s\n' "$stripped" | ${pkgs.gnugrep}/bin/grep -Eq 'webkit|libayatana-appindicator|GIO_EXTRA_MODULES|libgpg-error'; then
                echo "ERROR: $f wraps a Tauri/WebKitGTK AppImage via appimageTools.wrapType2; use mkTauriAppImage instead (see pkgs/AGENTS.md)." >&2
                fail=1
              fi
            fi
          done < <(${pkgs.findutils}/bin/find "$dir" -type f -name '*.nix' -print0)
        done

        if [ "$fail" -ne 0 ]; then
          exit 1
        fi
        touch "$out"
      '';

      # Аудит рантайм-замыкания Home Manager: запрещаем любые *-extracted AppImage
      # с зашитым libwebkit2gtk-*.so*, чтобы не возвращался софтрендер NVIDIA.
      no-bundled-webkit-appimages = pkgs.runCommand "check-no-bundled-webkit-appimages"
        {
          exportReferencesGraph = [
            "hm"
            self.homeConfigurations."zerg@zerg".config.home.path
          ];
        } ''
        fail=0
        while IFS= read -r path; do
          case "$path" in
            /nix/store/*-extracted)
              if [ -d "$path" ]; then
                hit=$(${pkgs.findutils}/bin/find "$path" -maxdepth 4 -name 'libwebkit2gtk-*.so*' -print -quit || true)
                if [ -n "$hit" ]; then
                  echo "ERROR: runtime closure contains bundled WebKitGTK AppImage: $path ($hit). Migrate to mkTauriAppImage." >&2
                  fail=1
                fi
              fi
              ;;
          esac
        done < <(${pkgs.gnugrep}/bin/grep -E '^/nix/store/' hm | ${pkgs.coreutils}/bin/sort -u)

        if [ "$fail" -ne 0 ]; then
          exit 1
        fi
        touch "$out"
      '';
    };
  };
}
