{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Metrics port from endpoints (9167)
  metricsPort = 9167;

  cfg = config.services.prometheus.exporters.unbound;
  # Upstream skips `num.queries_ip_ratelimited`; adds `unbound_queries_ip_ratelimited_total`
  exporter = pkgs.prometheus-unbound-exporter.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./unbound-exporter-ip-ratelimit.patch ];
  });
in
{
  services = {
    # Needed settings for stats
    unbound.settings = {
      server.extended-statistics = "yes";
      remote-control.control-enable = true;
    };
    prometheus.exporters.unbound = {
      enable = true;
      unbound.host = "unix:///run/unbound/unbound.socket";
      # Listen on backbone-inner interface
      listenAddress = lib.homelab.getOwnIpInNetwork "backbone-inner";
      port = metricsPort;
      openFirewall = false;
    };
  };

  # The module has no `package` option: same flags as its `ExecStart`, patched binary
  systemd.services.prometheus-unbound-exporter.serviceConfig.ExecStart = lib.mkForce ''
    ${exporter}/bin/unbound_exporter \
      --unbound.host "${cfg.unbound.host}" \
      --web.listen-address ${cfg.listenAddress}:${toString cfg.port} \
      --web.telemetry-path ${cfg.telemetryPath}
  '';

  # Firewall rule auto-generated from endpoints.metrics by manifest merge system
}
