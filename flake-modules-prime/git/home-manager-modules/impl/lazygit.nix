{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) getExe;
  inherit (config.my-colortheme.semantic.hex) activeFrameBorder inactiveFrameBorder;
  inherit (config.my-colortheme.raw.hex) fg-main;

  guess-scope = getExe (
    pkgs.writeShellApplication {
      name = "git-guess-scope";
      runtimeInputs = [
        pkgs.git
        pkgs.gnused
        pkgs.coreutils
        pkgs.gawk
      ];
      text = ''
        git diff --cached --name-only | while IFS= read -r f; do
          case "$f" in
            services/*/* | */services/*/*) n=''${f#*services/}; echo "srv:''${n%%/*}" ;;
            traits/*/* | */traits/*/*) n=''${f#*traits/}; echo "trt:''${n%%/*}" ;;
            hosts/*/* | */hosts/*/*) n=''${f#*hosts/}; echo "host:''${n%%/*}" ;;
            flake-modules-prime/*/*) n=''${f#flake-modules-prime/}; echo "mod:''${n%%/*}" ;;
            *) git log -1 --format=%s -- "$f" | sed -nE 's/^[a-z]+\(([^)]+)\)!?:.*/\1/p' ;;
          esac
        done | sort | uniq -c | sort -rn | awk 'NR == 1 { print $2 }'
      '';
    }
  );

  # All scopes used in recent history, most frequent first
  scope-suggestions = "git log --format=%s -1000 | ${getExe pkgs.gnused} -nE 's/^[a-z]+\\(([^)]+)\\)!?:.*/\\1/p' | sort | uniq -c | sort -rn | ${getExe pkgs.gawk} '{ print $2 }'";
in
{
  programs.lazygit = {
    enable = true;
    enableZshIntegration = false;
    settings = {
      gui.theme = {
        selectedLineBgColor = [ "#${inactiveFrameBorder}" ];
        selectedRangeBgColor = [ "#${inactiveFrameBorder}" ];
        activeBorderColor = [
          "#${activeFrameBorder}"
          "bold" # Otherwise strikethrough creeps in for some reason
        ];
        inactiveBorderColor = [ "#${inactiveFrameBorder}" ];
        optionsTextColor = [ "#${fg-main}" ];
      };

      # Disable update checks
      update.method = "never";

      git.pagers = [ { pager = "${getExe pkgs.diff-so-fancy}"; } ];
      # Doc:
      # https://github.com/jesseduffield/lazygit/blob/master/docs/Custom_Command_Keybindings.md
      customCommands = [
        {
          command = "{{ $scope := \"\" }}{{ if .Form.Scope }}{{ $scope = printf \"(%s)\" .Form.Scope }}{{ end }}git commit --message {{ printf \"%s%s: %s\" .Form.Type $scope .Form.Message | quote }}";
          context = "global";
          description = "Create new conventional commit";
          key = "<c-v>";
          loadingText = "Creating conventional commit...";
          prompts = [
            {
              key = "Type";
              title = "Type";
              type = "input";
              suggestions.command = "printf '%s\\n' feat fix chore refactor docs test ci perf style build revert";
            }
            {
              initialValue = "{{ runCommand \"${guess-scope}\" }}";
              key = "Scope";
              title = "Scope";
              type = "input";
              suggestions.command = scope-suggestions;
            }
            {
              initialValue = "";
              key = "Message";
              title = "message";
              type = "input";
            }
            {
              body = "Are you sure you want to commit?";
              key = "Confirm";
              title = "Commit";
              type = "confirm";
            }
          ];
        }
        {
          # Overrides the default "execute shell command" binding on `:` so
          # that vim muscle-memory (`:q`, `:q!`, `:wq`, `:x`) quits lazygit
          # instead of erroring out as an unknown shell command.
          command = "sh -c '{{ if or (eq .Form.Command \"q\") (eq .Form.Command \"q!\") (eq .Form.Command \"wq\") (eq .Form.Command \"x\") }}kill -INT $PPID{{ else }}{{.Form.Command}}{{ end }}'";
          context = "global";
          description = "Execute shell command (:q quits lazygit)";
          key = ":";
          loadingText = "Running...";
          prompts = [
            {
              key = "Command";
              title = "command:";
              type = "input";
            }
          ];
        }
      ];
    };
  };
}
