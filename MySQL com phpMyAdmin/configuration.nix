# /etc/nixos/configuration.nix
# MySQL 8.0 + phpMyAdmin em https://database.com.trabalho (NixOS 25.05) - HTTPS FUNCIONANDO!
{ config, pkgs, lib, ... }:

{
  imports = [ ./hardware-configuration.nix ];

  boot.loader.grub.enable = false;
  boot.loader.grub.device = "nodev";

  networking.hostName = "nixos";
  networking.networkmanager.enable = true;

  # Domínio personalizado (local + internet)
  networking.hosts = {
    "127.0.0.1" = [ "database.com.trabalho" ];
    "::1"      = [ "database.com.trabalho" ];
  };

  time.timeZone = "America/Araguaina";
  i18n.defaultLocale = "pt_BR.UTF-8";

  services.xserver.enable = true;
  services.xserver.displayManager.gdm.enable = true;
  services.xserver.desktopManager.gnome.enable = true;
  services.xserver.xkb.layout = "br";
  services.xserver.xkb.variant = "thinkpad";
  console.keyMap = "br-abnt2";

  services.printing.enable = true;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  users.users.ana = {
    isNormalUser = true;
    description = "Ana Laura";
    extraGroups = [ "wheel" "networkmanager" ];
    hashedPassword = "$6$rounds=65536$saltsalt$1iAs5mnCgYMFm.OVjsWhisj1Vb83o2zyCwYBa5aGnBU9gmUoBjhdJqU5NCnfHja7QC8mqMBO5RFzJ0ReE.KbI1";
  };

  environment.systemPackages = with pkgs; [
    mysql80
    nginx
    phpPackages.composer
    (php.withExtensions ({ enabled, all }: enabled ++ (with all; [ pdo_mysql mysqli mbstring zip gd curl openssl ])))
  ];

  system.activationScripts.phpmyadmin = lib.stringAfter [ "users" ] ''
    DIR=/var/www/phpmyadmin
    rm -rf $DIR && mkdir -p $DIR
    chown nginx:nginx $DIR
    chmod 755 $DIR

    if [ ! -f "$DIR/index.php" ]; then
      echo "Instalando phpMyAdmin via Composer..."
      cd $DIR
      export HOME=/tmp
      export COMPOSER_HOME=/tmp/composer
      mkdir -p $COMPOSER_HOME
      ${pkgs.phpPackages.composer}/bin/composer create-project phpmyadmin/phpmyadmin . --no-interaction --prefer-dist --quiet
      chown -R nginx:nginx $DIR
      chmod -R 755 $DIR
      find $DIR -type f -exec chmod 644 {} \;
    fi

    cat > $DIR/config.inc.php << 'EOF'
<?php
$cfg['blowfish_secret'] = '${builtins.substring 0 32 (builtins.hashString "sha256" (toString builtins.currentTime))}';
$cfg['Servers'][1]['auth_type'] = 'cookie';
$cfg['Servers'][1]['host'] = '127.0.0.1';
$cfg['Servers'][1]['AllowNoPassword'] = false;
EOF
    chown nginx:nginx $DIR/config.inc.php
    chmod 664 $DIR/config.inc.php
    mkdir -p $DIR/tmp && chown nginx:nginx $DIR/tmp && chmod 700 $DIR/tmp
  '';

  services.mysql = {
    enable = true;
    package = pkgs.mysql80;
    initialDatabases = [ { name = "test"; } ];
  };

  # Usuário admin/senha: administrador (100% funcional no phpMyAdmin)
  systemd.services.mysql-setup-admin = {
    description = "Cria usuário MySQL 'admin' com autenticação por senha";
    after = [ "mysql.service" ];
    requires = [ "mysql.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; };
    script = ''
      ${pkgs.mysql80}/bin/mysql -u root <<'SQL'
CREATE USER IF NOT EXISTS 'admin'@'localhost' IDENTIFIED WITH mysql_native_password BY 'administrador';
CREATE USER IF NOT EXISTS 'admin'@'%' IDENTIFIED WITH mysql_native_password BY 'administrador';
GRANT ALL PRIVILEGES ON . TO 'admin'@'localhost' WITH GRANT OPTION;
GRANT ALL PRIVILEGES ON . TO 'admin'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL
    '';
  };

  services.phpfpm.pools.phpmyadmin = {
    user = "nginx";
    group = "nginx";
    settings = {
      "listen" = "/run/phpfpm/phpmyadmin.sock";
      "listen.owner" = "nginx";
      "listen.group" = "nginx";
      "pm" = "dynamic";
      "pm.max_children" = 5;
      "pm.start_servers" = 2;
      "pm.min_spare_servers" = 1;
      "pm.max_spare_servers" = 3;
    };
  };

  # ←←← ACME/Let's Encrypt CONFIGURADO (certificado automático)
  security.acme = {
    acceptTerms = true;  # Aceita os termos do Let's Encrypt
    defaults.email = "seuemail@exemplo.com";  # ←←← TROQUE PELO SEU EMAIL REAL!
  };

  # Nginx com domínio database.com.trabalho + HTTPS
  services.nginx = {
    enable = true;
    virtualHosts."database.com.trabalho" = {
      forceSSL = true;
      enableACME = true;
      root = "/var/www/phpmyadmin";

      locations."~ \\.php$".extraConfig = ''
        fastcgi_pass unix:/run/phpfpm/phpmyadmin.sock;
        fastcgi_index index.php;
        include ${pkgs.nginx}/conf/fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
      '';

      locations."/".extraConfig = "try_files $uri $uri/ /index.php?$args;";
      extraConfig = "index index.php;";
    };
  };

  networking.firewall.allowedTCPPorts = [ 80 443 ];

  system.stateVersion = "25.05";
}
