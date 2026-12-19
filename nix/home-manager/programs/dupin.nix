{ inputs, ... }:
{
  imports = [ inputs.dupin.homeManagerModules.default ];

  # Raycast の代替として試行中。nightly のため版は flake.lock で固定する。
  # 設定は空にしておき、Dupin 側の Settings で変えられるようにする。
  programs.dupin = {
    enable = true;
    launchd.enable = true;
  };
}
