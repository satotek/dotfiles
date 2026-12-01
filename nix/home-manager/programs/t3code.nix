{
  config,
  lib,
  pkgs,
  ...
}:
let
  # 同梱 provider は llm-agents の別バージョンで、特に OpenCode は v1 なので、
  # PATH 経由で起動すると v2 が変換したデータベースを読めずに失敗する。
  # 実行ファイルは下の binaryPath で明示するため、同梱は丸ごと外す。
  t3code = pkgs.llm-agents.t3code.override { providerPackages = [ ]; };

  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;

  # 製品利用イベントと T3 Connect の接続トレースを止める。DO_NOT_TRACK も
  # 効くが、他ツールへ広げず T3 だけを対象にするため専用の変数を使う。
  telemetryEnv = {
    T3CODE_TELEMETRY_ENABLED = "false";
    T3CODE_OTEL_SDK_DISABLED = "1";
  };

  settings = {
    defaultModelSelection = {
      instanceId = "claudeAgent";
      model = "claude-opus-5-5";
      options = [
        {
          id = "effort";
          value = "medium";
        }
      ];
    };
    defaultRuntimeMode = "auto";

    # エージェントのバージョンは llm-agents で揃えるので、更新の通知は要らない。
    enableProviderUpdateChecks = false;

    # 再開時に cache なしで全 context を送り直さないため。
    idleCompaction = "beforeCacheExpires";

    # 委譲した子の thread は自分では settle しないので、既定の 14 日放置ルール
    # だけでは回収が追いつかない。子は settle 後 1 日と merge で回収し、
    # 人が使う worktree は週末を挟んでも残るよう放置日数を 5 日にする。
    # 未コミットの変更とブランチは残る。
    storageCleanup = {
      worktreeKeepWhen = "uncommitted-changes";
      worktreeAfterDays = 5;
      worktreeSettledAfterDays = 1;
      worktreeOnMerge = true;
      worktreeOnDelete = true;
      worktreeUnchanged = true;
      browserArtifactsAfterDays = 30;
      logsAfterDays = 30;
    };
    # 旧形式のキーは storageCleanup を丸ごと上書きするので、空にして一本化する。
    worktreeCleanup = null;

    # driver が欠けたインスタンスがあると settings.json 全体が読み込まれないので、
    # 必ず書く。displayName も省かない。解決済みのバイナリパスがラベルとして
    # 保存され、UI に /nix/store/... が出たままマージで残る。
    providerInstances =
      lib.mapAttrs
        (
          driver: instance:
          {
            inherit driver;
            enabled = true;
          }
          // instance
        )
        {
          claudeAgent = {
            displayName = "Claude";
            config.binaryPath = lib.getExe pkgs.llm-agents.claude-code;
          };
          # 仕事用アカウント。ID は設定画面が生成したものに合わせる。
          claudeAgent_claude_work = {
            driver = "claudeAgent";
            displayName = "Claude Work";
            config = {
              binaryPath = lib.getExe pkgs.llm-agents.claude-code;
              homePath = "${config.home.homeDirectory}/.claude_work";
            };
          };
          codex = {
            displayName = "Codex";
            config.binaryPath = lib.getExe pkgs.llm-agents.codex;
          };
          # grok の agent と名前が衝突するので、cursor-agent をパスで指定する。
          cursor = {
            displayName = "Cursor";
            config.binaryPath = lib.getExe pkgs.llm-agents.cursor-agent;
          };
          grok = {
            displayName = "Grok";
            config.binaryPath = lib.getExe pkgs.llm-agents.grok;
          };
          opencode = {
            displayName = "OpenCode";
            config.binaryPath = "${pkgs.llm-agents.opencode2}/bin/opencode2";
          };
          # 公式の ACP ランタイムは T3 が ~/.t3/tools/... に管理する。
          # binaryPath を空にして自動検出に任せる（旧設定の wrapper パスを上書きする）。
          antigravity = {
            displayName = "Antigravity";
            config.binaryPath = "";
          };
        }
      // {
        # dsh は ACP の local コマンドとして登録する。キーは T3 Code の
        # 設定画面が生成する acpRegistry の ID に合わせる。
        acpRegistry_local_acp = {
          driver = "acpRegistry";
          displayName = "Deepseek Harness";
          accentColor = "#4d6bfe";
          enabled = true;
          config = {
            source = "local";
            commandPath = "${pkgs.llm-agents.dsh}/bin/dsh";
            commandArgs = [
              "--profile"
              "acp"
            ];
          };
        };
      };
  };
in
{
  # 設定は Home Manager のモジュールが、アプリが書き戻したキーを残したまま
  # マージする。CLI の t3 もモジュールが入れる。
  programs.t3code = {
    enable = true;
    package = t3code;
    mutableUserSettings = true;
    userSettings = settings;
  };

  # CLI (`t3`) はシェルの環境を継承するので、ここで止める。
  home.sessionVariables = telemetryEnv;

  # Dock から起動したアプリはシェルの環境変数を継承しない。Orca と同じく、
  # launchd のユーザー環境にも入れてから起動させる。
  launchd.agents.t3code-env = lib.mkIf isDarwin {
    enable = true;
    config = {
      ProgramArguments = [
        "/bin/sh"
        "-c"
        (lib.concatStringsSep "; " (
          lib.mapAttrsToList (name: value: "/bin/launchctl setenv ${name} ${value}") telemetryEnv
        ))
      ];
      RunAtLoad = true;
    };
  };
}
