{ config, lib, pkgs, ... }:

{
  programs.nix-ld.enable = true;

  programs.nix-ld.libraries = with pkgs; [
    stdenv.cc.cc.lib
    zlib
    openssl
    curl
    # на всякий случай частые зависимости:
    glib
    libxkbcommon
    fontconfig
    freetype
    config.boot.kernelPackages.nvidia_x11
  ];
  
  environment.systemPackages = with pkgs; [
    openssl
    # Prisma engines (для работы без скачивания бинарников)
    prisma-engines

    glab
    github-cli
    warp-terminal
    lens
    kubectl
    lazygit

    # Редакторы
    zed-editor
    android-studio
    # jetbrains.idea

    # Language servers
    nil
    nixd
    typescript-language-server
    vscode-langservers-extracted
    yaml-language-server

    # Компиляторы и системы сборки
    # gcc
    # clang
    # cmake
    # meson
    # ninja
    # pkg-config

    # WORKAROUND DEV-FNM: fnm 1.39.0 не находит libzstd через pkg-config.
    # Upstream issue/PR: неизвестен. Удалить, когда штатный fnm собирается без добавок.
    (lib.warnIf (lib.getVersion fnm != "1.39.0")
      "WORKAROUND DEV-FNM: версия fnm изменилась; проверьте необходимость buildInputs"
      (fnm.overrideAttrs (old: {
        nativeBuildInputs = old.nativeBuildInputs ++ [ pkg-config ];
        buildInputs = (old.buildInputs or [ ]) ++ [ zstd ];
      })))
    pnpm
    # WORKAROUND DEV-BUN: Bun 1.4.4 не находит libstdc++ при загрузке нативных модулей.
    # Upstream issue/PR: неизвестен. Удалить, когда штатный Bun загружает sharp без обёртки.
    (lib.warnIf (lib.getVersion bun != "1.4.4")
      "WORKAROUND DEV-BUN: версия Bun изменилась; проверьте необходимость обёртки"
      (bun.overrideAttrs (old: {
        postFixup = (old.postFixup or "") + ''
          wrapProgram $out/bin/bun \
            --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ stdenv.cc.cc.lib ]}"
        '';
      })))

    # Локальная разработка jay-flow
    poppler-utils # pdftocairo для PDF-превью
    cloudflared   # туннель к MinIO для AI-worker

    # Платформы
    uv
    # nodejs_22
    # jdk21
    # gradle
    # python313
    # go

    # Rust — через rustup (управляет тулчейном самостоятельно)
    # rustup
  ];

  environment.sessionVariables = {
    # Prisma на NixOS: указываем системный schema-engine вместо скачивания
    PRISMA_SCHEMA_ENGINE_BINARY = "${pkgs.prisma-engines}/bin/schema-engine";
  };

  # direnv + nix-direnv уже включены в core.nix
  # programs.direnv и programs.direnv.nix-direnv — в core.nix
}
