Analise

{ config, pkgs, ... }:

{
  imports = [ ./hardware-configuration.nix ];

  boot.loader.grub.enable = true;
  boot.loader.grub.device = "/dev/sda";
  boot.loader.grub.useOSProber = true;

  networking.hostName = "nixos";
  networking.networkmanager.enable = true;

  time.timeZone = "America/Araguaina";
  i18n.defaultLocale = "pt_BR.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "pt_BR.UTF-8";
    LC_IDENTIFICATION = "pt_BR.UTF-8";
    LC_MEASUREMENT = "pt_BR.UTF-8";
    LC_MONETARY = "pt_BR.UTF-8";
    LC_NAME = "pt_BR.UTF-8";
    LC_NUMERIC = "pt_BR.UTF-8";
    LC_PAPER = "pt_BR.UTF-8";
    LC_TELEPHONE = "pt_BR.UTF-8";
    LC_TIME = "pt_BR.UTF-8";
  };

  services.xserver.enable = true;
  services.xserver.displayManager.gdm.enable = true;
  services.xserver.desktopManager.gnome.enable = true;
  services.xserver.xkb.layout = "br";
  services.xserver.xkb.variant = "thinkpad";
  console.keyMap = "br-abnt2";

  services.printing.enable = true;
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire.enable = true; services.pipewire.alsa.enable = true; services.pipewire.alsa.support32Bit = true; services.pipewire.pulse.enable = true;

  users.users.marcus = {
    isNormalUser = true;
    description = "Marcus";
    extraGroups = [ "networkmanager" "wheel" ];
  };

  services.displayManager.autoLogin.enable = true;
  services.displayManager.autoLogin.user = "marcus";
  systemd.services."getty@tty1".enable = false;
  systemd.services."autovt@tty1".enable = false;

  programs.firefox.enable = true;
  nixpkgs.config.allowUnfree = true;

  ### ================== SERVIDOR WIREGUARD – VERSÃO FINAL (Opção 2) ==================
  networking.wg-quick.interfaces.wg0 = {
    address = [ "10.66.66.1/24" "fd42:42:42::1/64" ];
    listenPort = 51820;
    privateKeyFile = "/etc/wireguard/private.key";

    postUp = ''
      # Força o forwarding (necessário em algumas VMs)
      echo 1 > /proc/sys/net/ipv4/ip_forward

      # Aceita absolutamente tudo que chega na interface wg0
      ${pkgs.iptables}/bin/iptables -I INPUT 1 -i wg0 -j ACCEPT
      ${pkgs.iptables}/bin/ip6tables -I INPUT 1 -i wg0 -j ACCEPT

      # NAT para saída na internet
      ${pkgs.iptables}/bin/iptables -t nat -A POSTROUTING -o enp0s3 -j MASQUERADE
    '';

    postDown = ''
      echo 0 > /proc/sys/net/ipv4/ip_forward 2>/dev/null || true
      ${pkgs.iptables}/bin/iptables -D INPUT -i wg0 -j ACCEPT 2>/dev/null || true
      ${pkgs.iptables}/bin/ip6tables -D INPUT -i wg0 -j ACCEPT 2>/dev/null || true
      ${pkgs.iptables}/bin/iptables -t nat -D POSTROUTING -o enp0s3 -j MASQUERADE 2>/dev/null || true
    '';

    # Apenas roteia tráfego da rede local + túnel (não mata a internet da VM)
          peers = [
        {
          publicKey = "H1nHGovkNr0GfKIifq8tO5bAmyYf2gHSPSM+axxylBQ=";  # ← chave real do seu Windows
          allowedIPs = [ "10.66.66.2/32" "fd42:42:42::2/128" ];
        }
	{
          publicKey = "3ODd/T+s6IMMKYWLi3HZBfXVTPApia9FwiLe3mZBHFo=";  # ← chave real do seu Windows
          allowedIPs = [ "10.66.66.3/32"];
        }
        
      ];
  };

  networking.firewall.allowedUDPPorts = [ 51820 ];

  system.activationScripts.wireguard-keys.text = ''
    KEYFILE=/etc/wireguard/private.key
    [ -f "$KEYFILE" ] || {
      mkdir -p /etc/wireguard
      chmod 700 /etc/wireguard
      ${pkgs.wireguard-tools}/bin/wg genkey > $KEYFILE
      chmod 600 $KEYFILE
      echo "Chave pública do servidor: $(${pkgs.wireguard-tools}/bin/wg pubkey < $KEYFILE)"
    }
  '';

  system.stateVersion = "25.05";
}

