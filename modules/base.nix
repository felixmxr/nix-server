{ config, pkgs, lib, ... }:

{
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernelParams = [
    "pcie_aspm=force"
  ];


  nix.settings.auto-optimise-store = true;

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  time.timeZone = "Europe/Vienna";

  services.openssh = {
    enable = true;

    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false; # also closes the PAM password route
      PermitRootLogin = "no";
    };

    # Passwords are only accepted from the local network; everywhere else
    # needs an SSH key (or Tailscale SSH).
    extraConfig = ''
      Match Address 192.168.1.0/24
        PasswordAuthentication yes
        KbdInteractiveAuthentication yes
    '';
  };

  # With both password methods disabled globally, the openssh module also
  # drops pam_unix from sshd's PAM stack, so the Match block above could
  # never authenticate. Keep the Unix password check in PAM; sshd itself
  # still only offers passwords to the LAN.
  security.pam.services.sshd.unixAuth = lib.mkForce true;

  nixpkgs.config.allowUnfree = true; 

  environment.systemPackages = with pkgs; [
    git
    gh
    vim
    htop
    btop
    tmux
    curl
    wget
    smartmontools
    powertop
    pciutils
    tree
    claude-code
    config.boot.kernelPackages.turbostat   # CPU frequency / power / C-state monitor (run with sudo)
  ];

  programs.nano = {
    enable = true;
    nanorc = ''
      set tabsize 2
      set tabstospaces
    '';
  };

  powerManagement.powertop.enable = true;

  programs.bash.loginShellInit = ''
    if [ "$USER" = "felix" ]; then
      cd /home/felix/nix-server
    fi
  '';

  programs.bash.shellAliases = {
    rebuild = "sudo nixos-rebuild switch --flake ~/nix-server#nix-server";
    rebuild-test = "sudo nixos-rebuild test --flake ~/nix-server#nix-server";
  };

  users.groups.storage = {};
  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users."felix" = {
    isNormalUser = true;
    description = "Felix Meixner";
    extraGroups = [ 
      "networkmanager"
      "wheel"
      "storage"
      "nextcloud"
      "media"];
    openssh.authorizedKeys.keys = [ "ssh-rsa AAAAB3NzaC1yc2EAAAABJQAAAQEAk0nxGBv2QCIhb5UbxeX/UMNG2Vrobpm1oJwe/yypwkCBCzBmU1jXsNLA08+pGAbS/v838nr8dwaKu91eCE7ZQSxEQmLI2sNETzhFuj2wjUIAcxraswoeNJesJURjXHB0n9o7T73vb43xnbWon/hOjBrde69jeT7EpkntjwuaOYhuK5Mg05cBb7xmO8sHcrOPHuhQGbsSc00QRJVJyDUAxgfm+0jDVXPDWR4UNaTPXQkQbyu4DO/SHFhzwD6qBeR+B86I3rTlf0nGxnv9cE8R8HNRI+Q/75GmziuQyRGwjJVHmd7phkbq7jqCdGNVtaRgKF71FW9slp8vHFs3qks3yQ==" ];
    packages = with pkgs; [
    #  thunderbird
    ];
  };


  security.sudo.extraRules = [
    {
      users = [ "felix" ];
      commands = [
        { command = "/run/current-system/sw/bin/nixos-rebuild"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl"; options = [ "NOPASSWD" ]; }
        # hdparm without a password: power state, standby/sleep, idle timer, drive info
        { command = "/run/current-system/sw/bin/hdparm -C *"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/hdparm -y *"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/hdparm -Y *"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/hdparm -S * *"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/hdparm -I *"; options = [ "NOPASSWD" ]; }
        # real power state without waking a sleeping drive (hdparm -C says "unknown" for idle_A/B/C)
        { command = "/run/current-system/sw/bin/smartctl -n standby -i /dev/sd?"; options = [ "NOPASSWD" ]; }
      ];
    }
  ];

}
