/**
  Runs `emacs-mcp-broker` as a user service next to the Emacs daemon, so
  org-roam is queryable over MCP at http://<host>:<port>/mcp.
*/
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.emacs-mcp-broker;
in
{
  options.services.emacs-mcp-broker = {
    enable = lib.mkEnableOption "read-only org-roam MCP bridge";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.emacs-mcp-broker;
      defaultText = lib.literalExpression "pkgs.emacs-mcp-broker";
    };
    emacsPackage = lib.mkOption {
      type = lib.types.package;
      default = if config.programs.emacs.enable then config.programs.emacs.finalPackage else pkgs.emacs;
      defaultText = lib.literalExpression "config.programs.emacs.finalPackage";
      description = "Emacs providing the `emacsclient` used to talk to the daemon.";
    };
    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 8765;
    };
  };

  config = lib.mkIf cfg.enable {
    # Linux only (systemd). On macOS, run the package by hand.
    assertions = [
      (lib.hm.assertions.assertPlatform "services.emacs-mcp-broker" pkgs lib.platforms.linux)
    ];

    systemd.user.services.emacs-mcp-broker = {
      Unit = {
        Description = "Read-only org-roam MCP bridge";
        After = [ "emacs.service" ];
      };
      Service = {
        ExecStart = lib.getExe cfg.package;
        Environment = [
          "PATH=${cfg.emacsPackage}/bin"
          "KANIM_MCP_HOST=${cfg.host}"
          "KANIM_MCP_PORT=${toString cfg.port}"
        ];
        Restart = "on-failure";
        NoNewPrivileges = true;
        PrivateTmp = false; # result files are written by the Emacs daemon, read here
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
