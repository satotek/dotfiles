{
  inputs,
  self,
  username,
  hostname,
  system,
}:
# macOS は nix-darwin がホームも適用する。standalone の
# homeConfigurations."<user>@<hostname>" を足すと、同じファイルを二つの
# activation が奪い合う。Linux / WSL の homeConfigurations とはモジュールを
# 共有し、入口だけ分ける。
inputs.nix-darwin.lib.darwinSystem {
  inherit system;

  specialArgs = {
    inherit
      inputs
      self
      username
      hostname
      ;
  };

  modules = [
    inputs.nix-homebrew.darwinModules.nix-homebrew
    inputs.home-manager.darwinModules.home-manager
    ../../nix-darwin/system.nix
    {
      users.users.${username} = {
        name = username;
        home = "/Users/${username}";
      };

      home-manager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        # 初回は standalone 世代が持っているファイルと衝突する。退避してから張り直す。
        backupFileExtension = "hm-bak";
        extraSpecialArgs = {
          inherit
            inputs
            self
            username
            hostname
            ;
        };
        users.${username} = {
          imports = [
            ../../home-manager/default.nix
            ../../home-manager/platforms/darwin.nix
          ]
          ++ (import ../../home-manager/roles.nix).select [
            "base"
            "dev"
            "rust"
            "ai"
            "secrets"
          ];

          # 26.11 に上げ済み。Home Manager Apps が実体コピーになる。下げない。
          home.stateVersion = "26.11";
          programs.home-manager.enable = true;
        };
      };
    }
  ];
}
