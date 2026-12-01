{ config, lib, pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    libreoffice-stable
    # mongodb-compass
    postman
    dbeaver-bin
    # WORKAROUND APP-OBSIDIAN-ELECTRON: Obsidian 1.15.1 падает с Electron 45.4.1 (origin).
    # Upstream: https://github.com/NixOS/nixpkgs/issues/594743 и https://github.com/NixOS/nixpkgs/pull/595024
    # Удалить после проверки штатного пакета на desktop-amd с обновлённым nixpkgs.
    (lib.warnIf (lib.getVersion obsidian != "1.15.1")
      "WORKAROUND APP-OBSIDIAN-ELECTRON: версия Obsidian изменилась; проверьте необходимость закрепления Electron 43"
      (obsidian.override { electron = electron_43; }))
    thunar
    # WORKAROUND APP-LOCALSEND-ZLIB: LocalSend 1.18.0 не находит libz.so.1 при запуске.
    # Upstream issue/PR: неизвестен. Удалить после проверки штатного пакета на целевой машине.
    (lib.warnIf (lib.getVersion localsend != "1.18.0")
      "WORKAROUND APP-LOCALSEND-ZLIB: версия LocalSend изменилась; проверьте необходимость обёртки"
      (symlinkJoin {
        name = "localsend-with-zlib";
        paths = [ localsend ];
        buildInputs = [ makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/localsend_app --prefix LD_LIBRARY_PATH : ${zlib}/lib
        '';
      }))
    (callPackage ../../packages/xdman.nix { })
    kdePackages.filelight

    qmk
    via

    # Recommended by https://discourse.nixos.org/t/via-vial-cant-find-my-keyboard/52525/5
    qmk-udev-rules
    qmk_hid
    vial
  ];

  hardware.keyboard.qmk.enable = true;
  services.udev.packages = [pkgs.via];
}
