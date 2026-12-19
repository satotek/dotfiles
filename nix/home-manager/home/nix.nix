{
  config,
  lib,
  pkgs,
  ...
}:
let
  homeDirectory = config.home.homeDirectory;
  dotfilesDir = "${homeDirectory}/dotfiles";
  # nh は内部で `nix --version` を実行するため、nix が PATH に無いと
  # "No output from nix --version command" で失敗する。launchd も systemd の
  # user manager もログインシェルの PATH を引き継がないので、ジョブ側で明示する。
  # store パスではなく profile を指し、nix 更新に追随させる。
  nhCleanPath = "/nix/var/nix/profiles/default/bin:/usr/bin:/bin:/usr/sbin:/sbin";
  # nix-output-monitor は TUI を描き直し続けるため、エージェントの実行ログや
  # パイプに流れると読めなくなる。端末でないときは通常のビルドログに切り替える。
  nomFlag = ''
    nom_flag=()
    if [ ! -t 1 ]; then
      nom_flag=(--no-nom)
    fi
  '';
  # OS の zsh では、Nix でビルドした fzf-tab のモジュールが glibc の違いで読み込めない。
  # Home Manager は /etc/passwd を変えられないため、切り替えは各マシンで一度だけ手で行い、ここでは漏れを知らせる。
  # nh は activation の出力を隠すので、nix-switch の後にも同じ確認を出す。
  # profile のパスは世代が変わっても同じなので、/etc/shells と chsh への登録は一度で済む。
  nixZsh = "${config.home.profileDirectory}/bin/zsh";
  checkLoginShell = pkgs.writeShellScript "check-login-shell" ''
    login_shell="$(${lib.getExe' pkgs.getent "getent"} passwd "$(${pkgs.coreutils}/bin/id -un)" | ${pkgs.coreutils}/bin/cut -d: -f7)"
    if [ "$login_shell" != ${lib.escapeShellArg nixZsh} ]; then
      echo "warning: login shell is $login_shell, not ${nixZsh}. Switch it once with:" >&2
      echo "  echo ${nixZsh} | sudo tee -a /etc/shells && chsh -s ${nixZsh}" >&2
    fi
  '';
  # Linux / WSL は standalone Home Manager。macOS はホームを内包した
  # nix-darwin なので、同じコマンドが darwin-rebuild を呼ぶ。有効化の段階だけ
  # nh が sudo で昇格するので、全体を sudo で包まない。
  # macOS の hostname はネットワーク次第で変わるため、設定上の名前を使う。
  # gh-nix と同じ理由で取得時のレート制限を避ける。未ログインでも switch 自体は続ける。
  ghToken = ''
    if token="$(gh auth token 2>/dev/null)"; then
      export NIX_CONFIG="access-tokens = github.com=$token"$'\n'"''${NIX_CONFIG:-}"
      unset token
    fi
  '';

  nixSwitch = pkgs.writeShellApplication {
    name = "nix-switch";
    runtimeInputs = [
      config.programs.nh.package
      pkgs.gh
    ];
    text = ''
      ${ghToken}
    ''
    + (
      if pkgs.stdenv.hostPlatform.isDarwin then
        ''
          ${nomFlag}
          exec nh darwin switch "${dotfilesDir}" -H "$(scutil --get LocalHostName)" "''${nom_flag[@]}" "$@"
        ''
      else
        ''
          ${nomFlag}
          # 未管理ファイルと衝突しても、エラーで止めず自動で .hm-bak に退避してから
          # symlink を張る。
          nh home switch "${dotfilesDir}" \
            -c "$(id -un)@$(hostname)" \
            -b "''${HOME_MANAGER_BACKUP_EXT:-hm-bak}" \
            "''${nom_flag[@]}" "$@"
          ${checkLoginShell}
        ''
    );
  };
in
{
  home.activation.checkLoginShell = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (
    lib.hm.dag.entryAfter [ "writeBoundary" ] "${checkLoginShell}"
  );

  # switch は nh に任せる。NH_FLAKE も設定されるので、素の `nh home switch` /
  # `nh darwin switch` でも dotfiles を参照できる。macOS で `nh home switch` は
  # 使わない。ホームは darwinConfigurations の中にある。
  programs.nh = {
    enable = true;
    flake = dotfilesDir;
    # Linux の standalone HM は home-manager と profile (home-manager-path) の
    # 2 プロファイルに世代を積む。ユーザーの timer で `nh clean user` を回し、
    # 両方を整理する。macOS はパッケージが /etc/profiles/per-user に入り、
    # system 側の launchd job (nix-darwin/nix-cleanup.nix) が root で
    # `nh clean all` を実行するため、ユーザー側の job は作らない。
    # 7 日以内の世代と最低 2 世代のロールバック先を残し、direnv などの開発用
    # GC root は保持する。GC 後に同一内容のファイルをハードリンクでまとめ、
    # store を 15% ほど縮める。
    clean = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      enable = true;
      dates = "weekly";
      extraArgs = [
        "--keep"
        "2"
        "--keep-since"
        "7d"
        "--no-gcroots"
        "--optimise"
      ];
    };
  };
  systemd.user.services.nh-clean.Service.Environment = lib.mkIf pkgs.stdenv.hostPlatform.isLinux [
    "PATH=${nhCleanPath}"
  ];

  xdg.configFile."nix/nix.conf".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/.config/nix/nix.conf";

  home.packages = [ nixSwitch ];
}
