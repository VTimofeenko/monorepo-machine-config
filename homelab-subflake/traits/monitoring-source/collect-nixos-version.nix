{ pkgs, config, ... }:
{
  systemd = {
    services.prometheus-node-export-nixos-version = {
      description = "Export NixOS deployment information for prometheus";
      script = ''
        cd $RUNTIME_DIRECTORY
        # `<rev>[-dirty]-<nixpkgs date>.<nixpkgs rev>`, see `trt:nix-config`
        NIXOS_VERSION=$(cat /run/current-system/nixos-version)
        if [[ $NIXOS_VERSION == *-dirty-* ]]; then
          NIXOS_VERSION_DIRTY=1
        else
          NIXOS_VERSION_DIRTY=0
        fi

        {
          # Strings are not a type in prometheus, so passing this as a label
          echo "nixos_version_info{version=\"''${NIXOS_VERSION%%-*}\"} $NIXOS_VERSION_DIRTY"
          # When the current generation was deployed; a reboot doesn't touch it.
          # Microvm guests have no system profile and skip this.
          if PROFILE=$(readlink /nix/var/nix/profiles/system); then
            echo "nixos_system_deployed_timestamp_seconds $(stat -c %Y "/nix/var/nix/profiles/$PROFILE")"
          fi
        } > nixos_version.prom.tmp
        mv nixos_version.prom.tmp nixos_version.prom
      '';
      path = [ pkgs.coreutils ];
      serviceConfig = {
        Type = "oneshot";
        RuntimeDirectory = [ "node_exporter_text" ];
        inherit (config.systemd.services.prometheus-node-exporter.serviceConfig) User;
        RuntimeDirectoryPreserve = true;
        # Hardening
        PrivateTmp = true;
        WorkingDirectory = "/tmp";
        DynamicUser = false;
        CapabilityBoundingSet = [ "" ];
        DeviceAllow = [ "" ];
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        NoNewPrivileges = true;
        PrivateDevices = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectSystem = "strict";
        RemoveIPC = true;
        RestrictAddressFamilies = [ ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        UMask = "0077";
      };
    };

    timers.prometheus-node-export-nixos-version = {
      timerConfig = {
        OnCalendar = "*:0/1";
        Persistent = true;
      };
      wantedBy = [ "multi-user.target" ];
    };
  };
}
