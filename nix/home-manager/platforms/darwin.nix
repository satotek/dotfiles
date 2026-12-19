{
  config,
  lib,
  pkgs,
  ...
}:
let
  homebrewPrefix = "/opt/homebrew";
  # Android Studio の SDK Manager が管理する SDK。adb を Studio と揃えるため Nix では入れない。
  androidHome = "${config.home.homeDirectory}/Library/Android/sdk";

  # nixpkgs の 1.6.2 は Apple のサインイン変更に追従しておらず、ログインが
  # DecodingError で失敗する。修正は 2.1.0 から。nixpkgs 版は SwiftPM の依存を
  # 生成し直さないと上げられないので、公式の署名済みバイナリをそのまま使う。
  # nixpkgs が 2.1.0 以上になったら pkgs.xcodes に戻す。
  xcodes = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "xcodes";
    version = "2.1.0";

    src = pkgs.fetchzip {
      url = "https://github.com/XcodesOrg/xcodes/releases/download/${finalAttrs.version}/xcodes.zip";
      stripRoot = false;
      hash = "sha256-yffHopseb030I95h0aTwlTk5Qbsmz5AB7ZjHnrX2wD4=";
    };

    nativeBuildInputs = [ pkgs.makeWrapper ];

    # strip などで署名を壊さないよう、バイナリには手を加えない。
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 xcodes $out/bin/xcodes
      wrapProgram $out/bin/xcodes --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.aria2 ]}
      runHook postInstall
    '';

    meta.platforms = pkgs.lib.platforms.darwin;
  });
in
{
  imports = [
    ../programs/omniwm.nix
    ../programs/karabiner.nix
    ../programs/mpv.nix
    ../programs/neorex.nix
    ../programs/dupin.nix
    ../programs/screvia.nix
    ../presets/terminal.nix
  ];

  # Xcode.app は Nix にも Homebrew にも載せず、xcodes で導入と切り替えを行う。
  home.packages = [
    xcodes
    pkgs.xcodegen
    # 常駐させず、使うときに ollama serve する。モデルは ~/.ollama に残る。
    pkgs.ollama
    # Android SDK の avdmanager は JAVA_HOME か PATH の java を使う。
    # Android Studio 同梱の JBR は PATH に出ないため、CLI 用の JDK を入れる。
    pkgs.zulu21
    # Vysor の代わり。cask にせず Nix に置くのは、版を flake.lock で決め、
    # ラッパーが同梱の adb を PATH の先頭に置くので Studio の外から起動しても繋がるため。
    pkgs.scrcpy
  ];

  home.sessionVariables = {
    ANDROID_HOME = androidHome;
    # XDG_CONFIG_HOME が設定されていると cmdline-tools は ~/.config/.android/avd を
    # 見るが、AVD の実体は ~/.android/avd にある。
    ANDROID_AVD_HOME = "${config.home.homeDirectory}/.android/avd";
    # avdmanager は PATH より JAVA_HOME を優先する。
    JAVA_HOME = "${pkgs.zulu21}";
    # `brew shellenv` は読み込むたびに path_helper を呼ぶので、prefix を直接宣言する。
    HOMEBREW_PREFIX = homebrewPrefix;
    HOMEBREW_CELLAR = "${homebrewPrefix}/Cellar";
    HOMEBREW_REPOSITORY = homebrewPrefix;
  };

  # 並びの意味は home/profile.nix を参照。
  xdg.configFile."profile".text = lib.mkMerge [
    (lib.mkOrder 800 ''
      if [ -x "${homebrewPrefix}/bin/brew" ]; then
        path_prepend "${homebrewPrefix}/sbin"
        path_prepend "${homebrewPrefix}/bin"

        if [ -n "''${ZSH_VERSION:-}" ]; then
          fpath=("${homebrewPrefix}/share/zsh/site-functions" $fpath)
          # FPATH が最初から入っていると zsh は組み込みの関数ディレクトリを足さない。
          # /bin/zsh の is-at-least や add-zsh-hook はここにある。
          if [ -d "/usr/share/zsh/''${ZSH_VERSION}/functions" ]; then
            fpath=($fpath "/usr/share/zsh/''${ZSH_VERSION}/functions")
          fi
          typeset -U fpath
          export FPATH
        fi

        [ -z "''${MANPATH-}" ] || export MANPATH=":''${MANPATH#:}"
        export INFOPATH="${homebrewPrefix}/share/info:''${INFOPATH:-}"
      fi

      # /etc/paths.d is where pkg installers (.NET, TeX, Wireshark, ...) register
      # their bin directories. nix-darwin's /etc/zprofile does not run path_helper,
      # and path_helper would reorder PATH ahead of Nix, so append the entries here.
      # Glob instead of $(ls) to avoid forking on every shell start. zsh's nomatch
      # would error on an empty directory, so null_glob is scoped to this function.
      paths_d_append() {
        local paths_file paths_entry
        [ -n "''${ZSH_VERSION:-}" ] && setopt local_options null_glob
        for paths_file in /etc/paths.d/*; do
          [ -f "$paths_file" ] || continue
          while IFS= read -r paths_entry || [ -n "$paths_entry" ]; do
            case "$paths_entry" in "" | "#"*) continue ;; esac
            # dotnet-cli-tools registers "~/.dotnet/tools", which path_helper never expands.
            case "$paths_entry" in "~"*) paths_entry="$HOME''${paths_entry#\~}" ;; esac
            [ -d "$paths_entry" ] && path_append "$paths_entry"
          done < "$paths_file"
        done
      }
      paths_d_append
      unset -f paths_d_append
    '')

    # OrbStack の docker / compose / credential helper。OrbStack に shell の設定を
    # 書き換えさせず、ここで PATH に入れる。
    (lib.mkOrder 1200 ''
      path_append "${config.home.homeDirectory}/.orbstack/bin"
    '')

    (lib.mkOrder 1200 ''
      if [ -d "${androidHome}" ]; then
        path_append "${androidHome}/platform-tools"
        path_append "${androidHome}/cmdline-tools/latest/bin"
        path_append "${androidHome}/emulator"
      fi
    '')
  ];
}
