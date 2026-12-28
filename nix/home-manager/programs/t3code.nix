{
  config,
  lib,
  pkgs,
  ...
}:
let
  # llm-agents の t3code は 0.1.15 以降の pnpm lockfile 解決で止まっていたが
  # 0.1.18 で解消したため戻す。更新は AI bot の追従に乗る。
  # ラッパーは provider を PATH 先頭に差す。claude/codex/grok は profile と
  # 同じ llm-agents 版なので結果は変わらないが、opencode は v2 を opencode 名で
  # 出す profile 側のリンクをshadowしないよう外す。
  t3code = pkgs.llm-agents.t3code.override {
    providerPackages = with pkgs.llm-agents; [
      claude-code
      codex
      grok
    ];
  };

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
    # デフォルトのアカウントが使えない時の保険。同モデルを別アカウントで受ける。
    fallbackModelSelection = {
      instanceId = "claudeAgent_claude_work";
      model = "claude-opus-5-5";
    };
    # 承認待ちで止まらないよう、新規スレッドは最初から full-access で始める。
    defaultRuntimeMode = "full-access";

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
    #
    # バイナリは原則 T3 の自動検出に任せ、PATH 上の profile の版を使わせる。
    # /nix/store のパスを書くと switch 時のマージが T3 の書き戻しと競合した
    # 回は古い版に固定されたまま残るため。名前で引くと誤検出するものだけ、
    # 版を含まない profile のパスで指す。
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
          };
          # 仕事用アカウント。ID は設定画面が生成したものに合わせる。
          claudeAgent_claude_work = {
            driver = "claudeAgent";
            displayName = "Claude Work";
            config.homePath = "${config.home.homeDirectory}/.claude_work";
          };
          codex = {
            displayName = "Codex";
          };
          grok = {
            displayName = "Grok";
          };
          opencode = {
            displayName = "OpenCode";
          };
          # T3 の自動検出は ~/.t3/tools に managed ランタイムを落とすので、
          # llm-agents で揃えた Nix 管理の agy を指す。
          antigravity = {
            displayName = "Antigravity";
            config.binaryPath = "${config.home.profileDirectory}/bin/agy";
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

    # clientSettings は実ファイルのうち意図したものだけ宣言する。残りは
    # T3 のデフォルトがそのまま永続化されたものなので宣言せず、将来の
    # デフォルト変更に追随させる。keybindings.json も同様にデフォルトの
    # 永続化だけだったため宣言なし。カスタムする場合は差分だけをここに書く
    # (マージは key+when 単位で宣言側が上書きする)。
    clientSettings = {
      notificationMode = "off";
      inAppNotificationsEnabled = false;
      confirmQuit = "hold";
      confirmThreadArchive = false;
      confirmThreadUnpin = false;
      panelAnimationDurationMs = 0;
      diffFilesCollapsed = true;
      diffIgnoreWhitespace = true;
      fontSizeInterface = 16;
      fontSizePrompt = 14;
      fontSizeCode = 13;
      fontSizeTerminal = 12;
      fontFamilyCode = "HackGen Console NF";
      fontFamilySans = "LINE Seed JP";
      language = "ja";
      snapShotEnabled = false;
      sidebarWorkingShelfEnabled = true;
      boringSidebarEnabled = true;
      boringSidebarMultilineRows = true;
    };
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
