# AusweisApp (German eID: online ID with the Personalausweis or eAT).
# Card readers: a USB/NFC reader through pcscd, or a phone with the
# AusweisApp as card reader over the LAN (openFirewall: UDP 24727 for pairing).
{
  programs.ausweisapp = {
    enable = true;
    openFirewall = true;
  };
  services.pcscd.enable = true;
}
