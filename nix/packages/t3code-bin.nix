{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
}:

let
  version = "0.1.17";

  # 上流の install.sh が使う自己完結アーカイブ。Node も pnpm も要らない。
  # 配布されているのはこの 3 プラットフォームだけ（Intel Mac のアセットは無い）。
  archives = {
    x86_64-linux = {
      asset = "linux-x64";
      hash = "sha256-v09ftCfMxE2YD2eIQlL+vI809ZAqwHc0wcrCsrM/My4=";
    };
    aarch64-linux = {
      asset = "linux-arm64";
      hash = "sha256-FuPyLcrQoyY9jIkIlhqwhafM38vGmr2UAPJip97w+TE=";
    };
    aarch64-darwin = {
      asset = "darwin-arm64";
      hash = "sha256-YC/V53UV4w8EyfGwi34upvShzYoytPN10NZp3QMPjOw=";
    };
  };

  archive =
    archives.${stdenvNoCC.hostPlatform.system}
      or (throw "t3code-bin: unsupported system ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "t3code-bin";
  inherit version;

  src = fetchurl {
    url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/t3-${version}-${archive.asset}.tar.gz";
    inherit (archive) hash;
  };

  sourceRoot = "t3-${version}-${archive.asset}";

  nativeBuildInputs = [ makeWrapper ];

  # Bun の自己展開バイナリは strip すると動かなくなる。
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/libexec $out/bin
    cp -a . $out/libexec/t3code

    # 実行ファイルは自分の隣に client/ と resource-monitor/ を期待するので、
    # libexec の実パスを exec する。argv0 が wrapper にならないよう makeWrapper を使う。
    makeWrapper $out/libexec/t3code/t3 $out/bin/t3 \
      --set-default T3CODE_TELEMETRY_ENABLED false \
      --set-default T3CODE_OTEL_SDK_DISABLED 1
    runHook postInstall
  '';

  meta = with lib; {
    description = "T3 Code CLI and headless server (official self-contained release)";
    homepage = "https://t3.codes";
    license = licenses.mit;
    mainProgram = "t3";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
  };
}
