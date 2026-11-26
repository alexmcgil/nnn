{ config, lib, pkgs, ... }:

let
  memoryDir = "${config.home.homeDirectory}/Documents/Personal/agent-memory";
  uvx = "${pkgs.uv}/bin/uvx";
  handoffGuidance = ''
    В начале новой сессии, до исследования репозиториев и внешних сервисов, восстанови контекст из Basic Memory (проект `agent-memory`): проверь активные заметки в `handoffs/`, затем выполни тематический поиск по задаче во всём проекте и прочитай подходящие заметки. Отсутствие подходящего handoff не означает отсутствие полезной памяти; не ограничивайся названиями заметок. Учитывай найденные правила пользователя, решения, пути репозиториев, ветки и способы доступа. Затем сверь относящиеся к задаче факты с актуальным источником; локальный checkout может быть устаревшим. При смене темы повтори тематический поиск. Если память недоступна, сообщи об этом и продолжай по доступным источникам, не выдавая отсутствие доступа за отсутствие заметок.

    Если останавливаешь незавершённую работу, обнови одну handoff-заметку: цель, репозитории, сделанное, проверки и следующий шаг. Не сохраняй пересказ чата.
  '';
in
{
  home.packages = with pkgs; [ uv codex opencode ];

  home.file.".codex/AGENTS.md".text = handoffGuidance;
  home.file.".codex-personal/AGENTS.md".text = handoffGuidance;
  xdg.configFile."opencode/AGENTS.md".text = handoffGuidance;

  # Конфиги агентов остаются изменяемыми: сохраняем остальные MCP и настройки.
  home.activation.basicMemory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "${memoryDir}" "$HOME/.basic-memory"
    config_file="$HOME/.basic-memory/config.json"
    temp_file=$(mktemp "$HOME/.basic-memory/config.json.XXXXXX")
    { if test -f "$config_file"; then cat "$config_file"; else printf '{}'; fi; } |
      ${pkgs.jq}/bin/jq --arg path "${memoryDir}" \
        '.projects = (.projects // {}) | .projects["agent-memory"] = { path: $path, mode: "local" } | .default_project = "agent-memory" | .project_root = $path' \
        > "$temp_file"
    if ! cmp -s "$config_file" "$temp_file"; then
      mv "$temp_file" "$config_file"
    else
      rm "$temp_file"
    fi

    for codex_home in "$HOME/.codex" "$HOME/.codex-personal"; do
      mkdir -p "$codex_home"
      CODEX_HOME="$codex_home" ${pkgs.codex}/bin/codex mcp add basic-memory -- ${uvx} basic-memory==1.0.0 mcp --project agent-memory
    done
    ${pkgs.opencode}/bin/opencode mcp add basic-memory --global -- ${uvx} basic-memory==1.0.0 mcp --project agent-memory
  '';
}
