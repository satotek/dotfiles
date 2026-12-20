{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.screvia;
  json = pkgs.formats.json { };
in
{
  options.programs.screvia.settings = lib.mkOption {
    inherit (json) type;
    default = { };
    description = ''
      Written to {file}`~/.config/screvia/config.json` and applied over
      Screvia's stored preferences at every launch. Keys named here win
      over values changed in Screvia's Settings; the rest stays
      app-managed. See screvia's docs/configuration.md.
    '';
  };

  config = {
    # 現在の実効値をそのまま宣言し、Nix 管理下に寄せたキー。
    programs.screvia.settings = {
      playSound = true;
      fileNameTemplate = "Screenshot-{date}-{time}";
    };

    xdg.configFile."screvia/config.json" = lib.mkIf (cfg.settings != { }) {
      source = json.generate "screvia-config.json" cfg.settings;
    };

    # 本体は Homebrew cask (nix/nix-darwin/homebrew.nix) で入れる。
    # ここでは Screvia の global hotkey と競合しないよう、システム標準の
    # スクリーンショット系 hotkey だけを無効化する。
    # ID は com.apple.symbolicHotKeys の定義:
    #   28 = ⌘⇧3, 29 = ⌃⌘⇧3 (クリップボードへ),
    #   30 = ⌘⇧4, 31 = ⌃⌘⇧4 (クリップボードへ), 184 = ⌘⇧5 (Tahoe 以降)
    # defaults write 経由で書くこと (plist ファイル直接編集は cfprefsd に上書きされる)。
    # checkAppManagementPermission が権限確認で止まる前に実行される位置に置く。
    # 順序は HM の世代によって揺れるため、linkGeneration ではなく
    # checkFilesChanged の直後・権限確認の前に固定する。
    home.activation.disableSystemScreenshotHotkeys =
      lib.hm.dag.entryBetween [ "checkFilesChanged" ] [ "checkAppManagementPermission" ]
        ''
          for hotkey_id in 28 29 30 31 184; do
            run /usr/bin/defaults write com.apple.symbolicHotKeys AppleSymbolicHotKeys -dict-add "$hotkey_id" '<dict><key>enabled</key><false/></dict>'
          done
          # Screvia 側の global hotkey をシステムと同じ ⌘⇧3〜9 に割り当て直す
          # (KeyboardShortcuts は UserDefaults に JSON 文字列で保存する)。
          run /usr/bin/defaults write dev.satotek.screvia KeyboardShortcuts_captureFullScreen -string '{"carbonModifiers":768,"carbonKeyCode":20}'
          run /usr/bin/defaults write dev.satotek.screvia KeyboardShortcuts_captureArea -string '{"carbonModifiers":768,"carbonKeyCode":21}'
          run /usr/bin/defaults write dev.satotek.screvia KeyboardShortcuts_captureWindow -string '{"carbonModifiers":768,"carbonKeyCode":23}'
          run /usr/bin/defaults write dev.satotek.screvia KeyboardShortcuts_captureScroll -string '{"carbonModifiers":768,"carbonKeyCode":22}'
          run /usr/bin/defaults write dev.satotek.screvia KeyboardShortcuts_captureText -string '{"carbonModifiers":768,"carbonKeyCode":26}'
          run /usr/bin/defaults write dev.satotek.screvia KeyboardShortcuts_captureLastArea -string '{"carbonModifiers":768,"carbonKeyCode":28}'
          run /usr/bin/defaults write dev.satotek.screvia KeyboardShortcuts_recordScreen -string '{"carbonModifiers":768,"carbonKeyCode":25}'
          # 書き込みだけでは現在のセッションの hotkey テーブルが更新されないため再読み込みする。
          run /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true
        '';
  };
}
