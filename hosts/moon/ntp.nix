# Time server for the home network (chrony; replaces systemd-timesyncd).
# moon syncs from public servers over NTS (authenticated NTP, so nobody on
# the way can shift its clock) and serves plain NTP to the LAN. Point the
# router's DHCP NTP option (42) at moon's address. Who may query it:
# ./firewall.nix (chrony itself answers everyone who gets through).
{ pkgs, ... }:
{
  # An empty RTC battery starts the clock years back: then no certificate is
  # valid, so blocky reaches no upstream, chrony resolves no server and the
  # clock stays wrong. chrony rewrites its drift file while it runs: its
  # time is close enough for certificates.
  systemd.services.clock-from-disk = {
    description = "Set a clock that is behind to the time chrony last wrote its drift file";
    wantedBy = [ "sysinit.target" ];
    before = [
      "chronyd.service"
      "blocky.service"
      "time-set.target"
    ];
    unitConfig = {
      DefaultDependencies = false;
      RequiresMountsFor = "/var/lib/chrony";
    };
    serviceConfig.Type = "oneshot";
    path = [ pkgs.coreutils ];
    script = ''
      last=$(stat -c %Y /var/lib/chrony/chrony.drift 2>/dev/null) || exit 0
      if [ "$(date +%s)" -lt "$last" ]; then
        date -s "@$last"
      fi
    '';
  };

  services.chrony = {
    enable = true;
    enableNTS = true;
    # Four NTS servers from three operators, so one wrong clock is outvoted
    servers = [
      "time.cloudflare.com"
      "nts.netnod.se"
      "ptbtime1.ptb.de"
      "ptbtime2.ptb.de"
    ];
    extraConfig = ''
      allow
      # NTS checks certificates against the clock; if the clock is lost
      # (empty RTC battery) allow the first sync without that check
      nocerttimecheck 1
    '';
  };
}
