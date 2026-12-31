{ config
, lib
, pkgs
, ...
}:
{
  programs.chromium = {
    enable = true;
    extraOpts = {
      "BraveRewardsDisabled" = true;
      "BraveAIChatEnabled" = false;
      "PasswordManagerEnabled" = false;

      "ExtensionInstallForcelist" = [
        "mnjggcdmjocbbbhaepdhghnkhapgblgc;https://google.com" # SponsorBlock
        "jinjgcalioegnnleocomhbbikfjgocmm;https://google.com" # Violentmonkey
        "ajofdfbaidgndichclgocbhgbeoolbif;https://google.com" # ScriptCat
      ];

      "CommandLineArgs" = [
        "--password-store=basic"
        "--disable-features=VaapiVideoDecoder"
        "--ignore-gpu-blocklist"
        "--enable-zero-copy"
        "--enable-features=UseOzonePlatform"
        "--ozone-platform=wayland"
      ];
    };
  };

  environment.systemPackages = with pkgs; [
    (runCommand "brave-wrapped"
      {
        nativeBuildInputs = [ makeWrapper ];
        meta.mainProgram = "brave";
      } ''
      mkdir -p $out/bin $out/share/applications
      makeWrapper ${brave}/bin/brave $out/bin/brave \
        --add-flags "--password-store=basic --enable-features=UseOzonePlatform --ozone-platform=wayland"

      for item in ${brave}/share/*; do
        name=$(basename "$item")
        if [ "$name" != "applications" ]; then
          ln -s "$item" "$out/share/$name"
        fi
      done

      for desktop in ${brave}/share/applications/*.desktop; do
        outDesktop="$out/share/applications/$(basename "$desktop")"
        cp --no-preserve=mode "$desktop" "$outDesktop"
        substituteInPlace "$outDesktop" \
          --replace-fail "${brave}/bin/brave" "$out/bin/brave"
      done
    '')
  ];
}
