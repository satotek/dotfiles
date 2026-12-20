{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ inputs.rex.homeManagerModules.default ];

  programs.rex = {
    enable = true;
    # Herdr 風の prefix キーバインド。変更後は `rex config reload` で反映する。
    config = ./rex/init.lua;
    # ガードは programs.ssh 経由で ~/.ssh/config に書かれるが、この dotfiles は
    # ~/.ssh/config を管理していない。ガードが無いとサーバーは TERM=xterm-rex を
    # 名乗らないので、外して警告だけ止める。
    sshGuard = false;
  };

  # macOS では Rex アプリがサーバーを動かすため、常駐サービスは Linux だけ。
  # Mac から接続したときにセッションが無くても待ち受けているよう常駐させる。
  services.rex.enable = lib.mkIf pkgs.stdenv.hostPlatform.isLinux true;

  # agent skill は rex 本体が生成する (rex skill setup)。setup は hook も
  # settings に入れるが、実ホームで走らせると HM 管理下の設定を書き換えて
  # しまうため、使い捨て HOME で生成した skill 本体だけを配る。
  home.activation.installRexSkill = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    rex_bin="${lib.getExe config.programs.rex.package}"
    skill_tmp="$(${pkgs.coreutils}/bin/mktemp -d "''${TMPDIR:-/tmp}/rex-skill.XXXXXX")"
    trap '${pkgs.coreutils}/bin/rm -rf "$skill_tmp"' EXIT

    run ${pkgs.coreutils}/bin/mkdir -p "$skill_tmp/home"
    if run ${pkgs.coreutils}/bin/env HOME="$skill_tmp/home" "$rex_bin" --autostart=false skill setup >/dev/null; then
      src="$skill_tmp/home/.agents/skills/rex/SKILL.md"
      if [ -f "$src" ]; then
        for dest in \
          "$HOME/.agents/skills/rex/SKILL.md" \
          "$HOME/.claude/skills/rex/SKILL.md" \
          "$HOME/.claude_work/skills/rex/SKILL.md"; do
          if [ ! -f "$dest" ] || ! ${pkgs.coreutils}/bin/cmp -s "$src" "$dest"; then
            run ${pkgs.coreutils}/bin/install -Dm644 "$src" "$dest"
          fi
        done
      fi
    fi
  '';
}
