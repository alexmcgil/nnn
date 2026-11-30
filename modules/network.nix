{ config, lib, pkgs, ... }:

let
  # WORKAROUND VPN-BUFFER: AmneziaVPN 5.0.3 читает таблицу маршрутов в буфер 8 KiB.
  # Upstream issue/PR: неизвестен. Удалить после исправления размера буфера upstream.
  amnezia-vpn = lib.warnIf (lib.getVersion pkgs.amnezia-vpn != "5.0.3.0")
    "WORKAROUND VPN-BUFFER: версия AmneziaVPN изменилась; проверьте необходимость патча буфера"
    (pkgs.amnezia-vpn.overrideAttrs (old: {
      # Клиент 5.0.3 читает всю таблицу маршрутов в 8 KiB и теряет шлюз при большом числе Docker-интерфейсов.
      # shortcut: буфер ограничен 256 KiB, заменить на upstream-исправление при его выпуске.
      postPatch = old.postPatch + ''
        substituteInPlace client/core/utils/networkUtilities.cpp \
          --replace-fail 'constexpr int BUFFER_SIZE = 8192;' 'constexpr int BUFFER_SIZE = 262144;'
      '';
    }));
in
{
  networking.networkmanager = {
    enable = true;
    # AmneziaVPN на Linux настраивает DNS через D-Bus API systemd-resolved.
    # Без этого интерфейс и handshake поднимаются, но доменный split tunnelling
    # остаётся без VPN-DNS (в журнале: DnsUtilsLinux DBus errors).
    dns = "systemd-resolved";
    plugins = with pkgs; [
      networkmanager-openconnect
    ];
  };

  services.resolved.enable = true;

  # Корпоративный VPN присылает Caila как точечный split-route через tun0,
  # откуда Docker-контейнеры не могут установить соединение. Убираем маршрут
  # до штатного vpnc-script: Caila остаётся на обычном default route.
  environment.etc."openconnect/vpnc-script".source = pkgs.writeShellScript "openconnect-vpnc-script" ''
    set -euo pipefail

    readonly excluded_address="158.160.128.184"
    readonly split_count="''${CISCO_SPLIT_INC:-0}"
    write_index=0

    for ((read_index = 0; read_index < split_count; read_index++)); do
      address_variable="CISCO_SPLIT_INC_''${read_index}_ADDR"
      mask_length_variable="CISCO_SPLIT_INC_''${read_index}_MASKLEN"
      address="''${!address_variable:-}"
      mask_length="''${!mask_length_variable:-}"

      if [[ "$address" == "$excluded_address" && "$mask_length" == "32" ]]; then
        continue
      fi

      for field in ADDR MASK MASKLEN PROTOCOL SPORT DPORT; do
        source_variable="CISCO_SPLIT_INC_''${read_index}_''${field}"
        target_variable="CISCO_SPLIT_INC_''${write_index}_''${field}"

        if [[ -v "$source_variable" ]]; then
          printf -v "$target_variable" '%s' "''${!source_variable}"
          export "$target_variable"
        else
          unset "$target_variable"
        fi
      done

      ((write_index += 1))
    done

    export CISCO_SPLIT_INC="$write_index"
    exec ${pkgs.vpnc-scripts}/bin/vpnc-script "$@"
  '';

  # Имя таблицы жёстко задано в Linux-клиенте Amnezia. На обычных дистрибутивах
  # его добавляет установщик, а в NixOS /etc декларативный, поэтому регистрируем
  # таблицу здесь. Она нужна для fwmark 0x3211 в split tunnelling.
  environment.etc."iproute2/rt_tables.d/amnezia.conf".text = ''
    201 amnvpnrt
  '';

  # Обычный WireGuard встроен в ядро, а AmneziaWG требует отдельного модуля.
  # Одних amneziawg-tools недостаточно: без модуля GUI создаёт интерфейс, но не
  # может применить AWG-параметры Jc/Jmin/Jmax и соединение остаётся без handshake.
  boot.extraModulePackages = [ config.boot.kernelPackages.amneziawg ];
  boot.kernelModules = [ "amneziawg" ];

  # wireguard-tools и amneziawg-tools нужны для wg/wg-quick и awg/awg-quick.
  environment.systemPackages = [
    amnezia-vpn
    pkgs.amneziawg-tools
    pkgs.wireguard-tools
  ];

  systemd.services.amneziavpn = {
    description = "AmneziaVPN Background Service";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];
    # WORKAROUND VPN-PATH: AmneziaVPN 5.0.3 вызывает ip/sysctl через sudo без абсолютного пути.
    # Upstream issue/PR: неизвестен. Удалить лишние пути после исправления вызовов upstream.
    # Daemon запускает эти программы по коротким именам для firewall, policy
    # routing и split tunnelling. Amnezia 5.0.3 также вызывает ip/sysctl через
    # sudo даже из root-сервиса. Без них QProcess возвращает -2.
    path = lib.warnIf (lib.getVersion pkgs.amnezia-vpn != "5.0.3.0")
      "WORKAROUND VPN-PATH: версия AmneziaVPN изменилась; проверьте необходимость путей сервиса"
      (with pkgs; [
        bash
        coreutils
        findutils
        gawk
        gnugrep
        iproute2
        iptables
        sudo
      ]);
    serviceConfig = {
      Type = "simple";
      ExecStart = "${amnezia-vpn}/bin/AmneziaVPN-service";
      Restart = "on-failure";
      RestartSec = "1s";
    };
  };

  # Разрешить wg-quick поднимать интерфейсы (нужен для wg-quick up/down)
  networking.firewall.checkReversePath = "loose";

  # Брандмауэр
  networking.firewall = {
    enable = true;
    # Контейнеры ходят на хост по bridge-адресу (docker compose → dev-серверы,
    # напр. restate вызывает workflow-рантаймы на 9080-9083). Без этого пакеты
    # с bridge-интерфейса режет INPUT, и виден только таймаут.
    trustedInterfaces = [ "docker0" "br-+" ];
    allowedTCPPorts = [ 25565 8188 3000 5173 1234 8096 53317 6767 8123 8766 ];
    allowedUDPPorts = [ 25565 8188 1234 8096 53317 6767 8123 8766 ];
    # Открываем порты при необходимости в конкретных модулях (jellyfin, sunshine и т.д.)
  };

  # SSH включён здесь для удобства (детали в modules/services/ssh.nix)
  services.openssh.enable = true;
}
