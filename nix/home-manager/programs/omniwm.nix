{
  config,
  pkgs,
  ...
}:
let
  dotfilesDir = "${config.home.homeDirectory}/dotfiles";
in
{
  programs.omniwm = {
    enable = true;
    launchd.enable = true;
  };

  # settings.luau は GUI も書き直すため、store コピーではなくリポジトリを直接指す。
  # 宣言した値以外は OmniWM のデフォルトが効き、GUI での変更はリポジトリ側に残る。
  xdg.configFile."omniwm/settings.luau" = {
    source = config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/.config/omniwm/settings.luau";
    force = true;
  };

  # 既定の full-width bar だとメニューバーが常時自動非表示になるため compact に上書きする。
  xdg.configFile."omniwm/shell/shell.toml".source =
    (pkgs.formats.toml { }).generate "omniwm-shell.toml"
      {
        profiles.default = {
          leading = [ "workspaces" ];
          center = [ ];
          trailing = [ ];
          workspaceBar = {
            position = "overlappingMenuBar";
            fullWidth = false;
            reserveLayoutSpace = false;
          };
        };
      };
}
