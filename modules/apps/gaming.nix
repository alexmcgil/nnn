{ config, lib, pkgs, inputs, ... }:

# AAGL (Anime Game Launcher) требует cachix:
# nix-shell -p cachix --run 'cachix use ezkea'
# Кэш прописан в modules/core.nix → nix.settings.substituters

{
  # AAGL модуль из flake-input
  imports = [ inputs.aagl.nixosModules.default ];

  programs.anime-game-launcher.enable = true;

  environment.systemPackages = with pkgs; [
    lutris
    bottles
    heroic             # Heroic Games Launcher (Epic/GOG/Amazon)
    chiaki-ng
    prismlauncher      # Minecraft
    mcpelauncher-ui-qt
    temurin-bin-21   # для Minecraft 1.21+ нужна Java 21
    temurin-bin-17   # для 1.17–1.20.x
    temurin-bin-8    # для старых версий (1.16 и ниже)
    
    mangohud
    goverlay           # GUI для MangoHud
    protontricks
    protonup-qt        # GE-Proton установка
    winetricks
    wineWow64Packages.stagingFull
    umu-launcher       # Unified Launcher для Proton

    protonup-ng
  ];
}
