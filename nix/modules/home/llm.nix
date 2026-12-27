{
  config,
  pkgs,
  lib,
  perSystem,
  ...
}:

let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  isMacOS = pkgs.stdenv.hostPlatform.isDarwin;
  agents = ../../../pi/AGENTS.md;
in
{
  home.packages = [
    perSystem.llm-agents.pi
  ]
  ++ lib.optionals isLinux [
    perSystem.llm-agents.claude-agent-acp
    perSystem.llm-agents.codex-acp
    perSystem.llm-agents.gemini-cli
  ]
  ++ lib.optionals isMacOS [
    pkgs.copilot-language-server
    perSystem.llm-agents.copilot-cli
  ];

  programs.claude-code = {
    enable = isLinux;
    package = perSystem.llm-agents.claude-code;
    context = agents;
  };

  programs.codex = {
    enable = isLinux;
    package = perSystem.llm-agents.codex;
    context = agents;
  };

  programs.opencode = {
    enable = isLinux;
    package = perSystem.llm-agents.opencode;
    context = agents;
  };

  # See: https://github.com/earendil-works/pi-coding-agent/blob/main/docs/keybindings.md
  home.file.".pi/agent/keybindings.json".text = builtins.toJSON {
    "tui.editor.cursorUp" = [
      "up"
      "ctrl+p"
    ];
    "tui.editor.cursorDown" = [
      "down"
      "ctrl+n"
    ];
    "tui.editor.cursorLeft" = [
      "left"
      "ctrl+b"
    ];
    "tui.editor.cursorRight" = [
      "right"
      "ctrl+f"
    ];
    "tui.editor.cursorWordLeft" = [
      "alt+left"
      "ctrl+left"
      "alt+b"
    ];
    "tui.editor.cursorWordRight" = [
      "alt+right"
      "ctrl+right"
      "alt+f"
    ];
    "tui.editor.cursorLineStart" = [
      "home"
      "ctrl+a"
    ];
    "tui.editor.cursorLineEnd" = [
      "end"
      "ctrl+e"
    ];

    "tui.editor.deleteCharBackward" = [
      "backspace"
      "ctrl+h"
    ];
    "tui.editor.deleteCharForward" = [
      "delete"
      "ctrl+d"
    ];
    "tui.editor.deleteWordBackward" = [
      "ctrl+w"
      "alt+backspace"
    ];
    "tui.editor.deleteWordForward" = [
      "alt+d"
      "alt+delete"
    ];
    "tui.editor.deleteToLineStart" = [ "ctrl+u" ];
    "tui.editor.deleteToLineEnd" = [ "ctrl+k" ];

    "tui.editor.yank" = [ "ctrl+y" ];
    "tui.editor.yankPop" = [ "alt+y" ];

    # pi's default model cycle bindings are C-p/C-S-p, which fucks with my emacs memory.
    "app.model.cycleForward" = [ "alt+m" ];
    "app.model.cycleBackward" = [ "shift+alt+m" ];

    "tui.input.newLine" = [
      "shift+enter"
      "ctrl+j"
    ];
    "tui.input.submit" = [ "enter" ];

    # arrow keys are used for pane nav
    "tui.select.up" = [
      "ctrl+p"
    ];
    "tui.select.down" = [
      "ctrl+n"
    ];
    "tui.select.pageUp" = [
      "pageUp"
      "alt+v"
    ];
    "tui.select.pageDown" = [
      "pageDown"
      "ctrl+v"
    ];

    # App-level bindings carried over from the previously hand-managed
    # ~/.pi/agent/keybindings.json so nothing regresses on the Linux hosts.
    "app.message.dequeue" = [
      "alt+up"
      "alt+p"
    ];
    "app.tree.foldOrUp" = [
      "ctrl+left"
      "alt+left"
      "ctrl+b"
    ];
    "app.tree.unfoldOrDown" = [
      "ctrl+right"
      "alt+right"
      "ctrl+f"
    ];
    "app.session.togglePath" = [ "alt+p" ];
    "app.session.toggleNamedFilter" = [ "alt+n" ];
    "app.models.toggleProvider" = [ "alt+g" ];
    "app.models.reorderUp" = [
      "alt+up"
      "alt+p"
    ];
    "app.models.reorderDown" = [
      "alt+down"
      "alt+n"
    ];
  };

  # Global agent guidelines and skills, previously unmanaged real files under
  # ~/.pi/agent. settings.json is intentionally left out for now because pi
  # mutates it at runtime (e.g. lastChangelogVersion).
  home.file.".pi/agent/AGENTS.md".source = agents;
  home.file.".pi/agent/skills".source = ../../../pi/skills;
  home.file.".pi/agent/extensions".source = ../../../pi/extensions;
  home.file.".gemini/GEMINI.md" = lib.mkIf isLinux { source = agents; };
  home.file.".copilot/copilot-instructions.md" = lib.mkIf isMacOS { source = agents; };

}
