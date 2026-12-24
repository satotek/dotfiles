{ pkgs, ... }:
let
  # gem-ai から tailnet 上の他マシンへ TCP を出すため、kernel TUN で動かす。
  # Home Manager は root のサービスを置けないので、ユーザーユニットから sudo -n で
  # tailscaled を起動する。statedir とソケットはユーザー側のままにし、下の CLI
  # ラッパーが同じソケットを使えるようにする。
  socket = "\${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/tailscale/tailscaled.sock";

  # CLI の既定のソケットは /var/run なので、ユーザーサービスのソケットを渡すラッパーを
  # tailscale として置く。`tailscale serve` などもこれを PATH から呼ぶ。
  tailscaleCli = pkgs.writeShellScriptBin "tailscale" ''
    exec ${pkgs.tailscale}/bin/tailscale --socket="${socket}" "$@"
  '';

  # T3 Code は loopback にしか listen しないので、tailnet へは Serve で出す。
  # WebUI はルートの静的配信で、backend の HTTP/WS は /api・/ws (+/ws/voice)・
  # /mcp/up に集約される。そのためルートは公開せず、その3系統だけをマウントとして
  # 出す。ブラウザの WebUI は tailnet から開けないが、デスクトップ
  # アプリなどの backend クライアントはそのまま使える。新規 backend 経路が
  # 増えたらここに足すこと。
  # 443 の既存 Serve（旧 `t3 up` 由来の残留で root 公開だった）も同じマウントに
  # 付け直して HM 管理下に寄せる。loopback の sshd:443 とは tailscale0 上の
  # 別 listen なので競合しない。設定は tailscaled 側にも残るが VM を作り直すと
  # 消えるので、起動のたびに入れ直す。
  serveT3 = pkgs.writeShellScript "tailscale-serve-t3" ''
    apply_port() {
      local port=$1
      local mount
      ${tailscaleCli}/bin/tailscale serve --https="$port" off >/dev/null 2>&1 || true
      for mount in api ws mcp/up; do
        ${tailscaleCli}/bin/tailscale serve --bg --https="$port" --set-path="/$mount" "http://127.0.0.1:3773/$mount" || return 1
      done
    }
    for _ in 1 2 3 4 5; do
      if apply_port 443 && apply_port 7443; then
        exit 0
      fi
      sleep 2
    done
    exit 1
  '';
in
{
  home.packages = [ tailscaleCli ];

  systemd.user.services.tailscale-serve-t3 = {
    Unit = {
      Description = "Expose T3 Code backend (/api, /ws, /mcp/up) on the tailnet via Tailscale Serve";
      After = [ "tailscaled.service" ];
      Wants = [ "tailscaled.service" ];
    };

    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = serveT3;
    };

    Install.WantedBy = [ "default.target" ];
  };

  # 初回だけ `tailscale up` でブラウザから承認する。ノードの鍵は statedir に残るので、
  # 以後は起動するだけでつながる。
  systemd.user.services.tailscaled = {
    Unit = {
      Description = "Tailscale node agent (kernel TUN)";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };

    Service = {
      Type = "simple";
      # %S は ~/.local/state、%t は $XDG_RUNTIME_DIR。どちらも systemd が作って権限を揃える。
      StateDirectory = "tailscale";
      RuntimeDirectory = "tailscale";
      ExecStart = "/usr/bin/sudo -n ${pkgs.tailscale}/bin/tailscaled --tun=tailscale0 --statedir=%S/tailscale --socket=%t/tailscale/tailscaled.sock";
      Restart = "on-failure";
      RestartSec = 5;
    };

    Install.WantedBy = [ "default.target" ];
  };
}
