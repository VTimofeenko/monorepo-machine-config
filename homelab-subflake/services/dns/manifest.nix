{ lib, ... }:
{
  module = ./unbound.nix;

  # Unbound (recursive DNS) listens on port 53
  # Exposed on LAN and other configured networks
  endpoints = {
    dns = {
      port = 53;
      protocol = "udp";
    };
    metrics = {
      port = 9167;
      protocol = "tcp";
    };
  };

  endpointsConfig = import ./non-functional/endpoints-config.nix;

  # Custom firewall - opens DNS port on configured network interfaces (not just backbone)
  firewall = ./non-functional/firewall.nix;

  observability = {
    # Unbound exporter metrics
    metrics.main = {
      impl = ./non-functional/metrics.nix;
      units = [ "prometheus-unbound-exporter.service" ];
    };

    probes = {
      enable = true;
      prometheusImpl = ./non-functional/probes.nix;
    };

    alerts.prometheusImpl = ./non-functional/alerts.nix;
    logging = {
      impl = ./non-functional/logging.nix;
      units = [ "unbound.service" ];
    };
  };

  multiInstance = true;

  # No backups - stateless service
  # No storage - stateless service

  srvLib = import ./srv-lib.nix { inherit lib; };

  roamNodes = [ "0a204525-c81c-457f-8c24-26cd65803b9d" ];
}
