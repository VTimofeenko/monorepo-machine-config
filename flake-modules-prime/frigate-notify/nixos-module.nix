{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.frigate-notify;
  format = pkgs.formats.yaml { };
in
{
  options = {
    services.frigate-notify = {
      enable = lib.mkEnableOption "Frigate Notify";

      package = lib.mkOption {
        type = lib.types.package;
        default = pkgs.frigate-notify;
        description = "The frigate-notify package to use.";
      };

      settings = lib.mkOption {
        type = format.type;
        default = { };
        description = ''
          Configuration for frigate-notify.
          See <https://github.com/0x2142/frigate-notify> for details.
        '';
      };

      secretFiles = lib.mkOption {
        type = lib.types.attrsOf lib.types.path;
        default = { };
        example = {
          FN_FRIGATE__MQTT__PASSWORD = "/run/secrets/mqtt_password";
        };
        description = ''
          Map of `FN_`-prefixed config env var names to files holding their values.
          Passed in through systemd credentials (`LoadCredential=`), so files may be root-only.
          Takes precedence over `settings`.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.frigate-notify = {
      description = "Frigate Notify Service";
      wantedBy = [ "multi-user.target" ];

      environment = lib.mapAttrs (name: _: "%d/${name}") cfg.secretFiles;

      serviceConfig = {
        LoadCredential = lib.mapAttrsToList (name: path: "${name}:${path}") cfg.secretFiles;
        ExecStart = "${cfg.package}/bin/frigate-notify -c ${format.generate "config.yml" cfg.settings}";
        Restart = "always";

        DynamicUser = true;
        StateDirectory = "frigate-notify";
        WorkingDirectory = "/var/lib/frigate-notify";

        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
      };
    };
  };
}
