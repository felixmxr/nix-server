{ pkgs, ... }:

{
  systemd.services.claude-remote-control = {
    description = "Claude Code Remote Control (claude.ai/code and mobile app)";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];

    unitConfig = {
      StartLimitIntervalSec = 300;
      StartLimitBurst = 10;
    };

    serviceConfig = {
      Type = "simple";
      User = "felix";
      Group = "users";
      WorkingDirectory = "/home/felix/nix-server";
      Environment = "HOME=/home/felix";
      ExecStart = "${pkgs.claude-code}/bin/claude remote-control";
      Restart = "on-failure";
      RestartSec = "5";
    };
  };
}
