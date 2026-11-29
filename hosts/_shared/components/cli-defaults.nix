{
  inputs,
  pkgs,
  ...
}:

{
  imports = [ inputs.nix-index-database.nixosModules.nix-index ];

  # Prebuilt package index: `nix-locate bin/foo`, `, foo` runs foo once
  # without installing it, and a missing command says which package has it.
  # Workstations only: the index is ~190 MB.
  programs.nix-index-database.comma.enable = true;

  environment.systemPackages = with pkgs; [
    # CLI Tools and more
    fastfetch

    # git (git and git-lfs: ./git.nix)
    lazygit
    git-extras

    yazi
    direnv
    curl
    wget

    # archives
    zip
    xz
    unzip
    p7zip

    # utils
    ripgrep # recursively searches directories for a regex pattern
    jq # A lightweight and flexible command-line JSON processor
    yq-go # yaml processor https://github.com/mikefarah/yq
    eza # A modern replacement for ‘ls’
    fzf # A command-line fuzzy finder
    grc # Frontend colouriser

    # networking tools
    mtr # A network diagnostic tool
    iperf3 # Network throughput tool
    dnsutils # `dig` + `nslookup`
    ldns # replacement of `dig`, it provide the command `drill`
    nmap # A utility for network discovery and security auditing
    ipcalc # it is a calculator for the IPv4/v6 addresses

    # misc
    file
    which
    tree
    gnused
    gnutar
    gawk
    zstd
    gnupg
    openssl

    # productivity
    iotop # io monitoring
    iftop # network monitoring

    bat # fancy cat
    fd # alternative to find
    z-lua # better cd

    # system call monitoring
    strace # system call monitoring
    ltrace # library call monitoring
    lsof # list open files

    # system tools
    sysstat
    lm_sensors # for `sensors` command
    ethtool
    pciutils # lspci
    usbutils # lsusb

    # media tools
    ffmpeg

    # database
    sqlite
  ];
}
