cask "screvia" do
  version "0.8.0"
  sha256 "351d34fe088488da78c34ef5f7993b1addd9d2db6b2c51bd0407229a37f92f29"

  url "https://github.com/satotek/screvia/releases/download/v#{version}/Screvia-#{version}.dmg"
  name "Screvia"
  desc "Native macOS screenshot app built on ScreenCaptureKit"
  homepage "https://github.com/satotek/screvia"

  livecheck do
    url :url
    strategy :github_releases do |json, regex|
      json.map do |release|
        next if release["draft"] || release["prerelease"]

        release["tag_name"]&.[](regex, 1)
      end
    end
    regex(/^v?(\d+(?:\.\d+)+)$/i)
  end

  # 上流の要件は macOS 15 以降 (Apple silicon / Intel 両対応)。
  depends_on macos: :sequoia

  app "Screvia.app"

  postflight_steps do
    # 上流は署名のみで公証を受けていない。quarantine 属性が残ると
    # Gatekeeper が初回起動を止めるため外す (Release の SHA-256 は
    # Homebrew が検証する)。全リリース共通の署名なので、入れ替えでも
    # Screen Recording / Accessibility の許可は引き継がれる。
    run "/usr/bin/xattr",
        args:           ["-dr", "com.apple.quarantine", "/Applications/Screvia.app"],
        must_succeed:   false,
        writable_paths: ["Screvia.app"],
        writable_base:  :appdir
    terminate_process "Screvia"
  end

  uninstall_preflight_steps do
    terminate_process "Screvia"
  end

  zap trash: [
    "~/Library/Application Support/Screvia",
    "~/Library/Preferences/dev.satotek.screvia.plist",
  ]

  caveats <<~EOS
    macOS 15 以降が必要です。

    未公証アプリのため、インストール時に quarantine 属性を外しています。
    初回起動時に Screen Recording 権限の許可が必要です。

    Screvia 自体にも Sparkle による自動更新があります。版を dotfiles で
    固定したい場合はアプリ側の自動更新を切ってください。
  EOS
end
