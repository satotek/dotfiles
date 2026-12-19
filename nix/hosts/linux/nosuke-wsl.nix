{
  system,
  hostname ? system,
}:
# role の重複を避け、共通の Linux 構成に WSL 固有の連携を追加する。
let
  base = import ./nosuke.nix { inherit system hostname; };
in
base
// {
  extraModules = base.extraModules ++ [
    # Windows 側の T3 Code（3773、mirrored networking で loopback を共有）と
    # 競合しないよう、WSL 側のサーバーは 3774 で動かす。
    (import ../../home-manager/programs/t3code-server.nix { port = 3774; })
  ];
}
