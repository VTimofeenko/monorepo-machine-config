/**
  Dead man's switch: probes `srv:healthchecks`, probe alerts when they stop.
  Complementary to "WAN is ded" alert
*/
{ lib, ... }:
let
  serviceName = "healthchecks";
  cfg = lib.homelab.getServiceConfig serviceName;
  slug = "network-access-check";
in
{
  services.prometheus.scrapeConfigs = [
    {
      job_name = "${serviceName}-ping-probe";
      # Healthchecks only needs one ping per period; 1m keeps the series from going stale
      scrape_interval = "1m";
      metrics_path = "/probe";
      params.module = [ "http_2xx" ];
      static_configs = [
        {
          targets = [ "https://${lib.homelab.getServiceFqdn serviceName}/ping/${cfg.pingKey}/${slug}?create=1" ];
          labels = {
            probe = "ping";
            resource = "srv:${serviceName}";
            service = serviceName;
          };
        }
      ];
      relabel_configs = [
        {
          source_labels = [ "__address__" ];
          target_label = "__param_target";
        }
        # The target carries the ping key; keep it out of the `instance` label
        {
          target_label = "instance";
          replacement = slug;
        }
        {
          target_label = "__address__";
          replacement = (lib.homelab.getSrvLib "prometheus").blackboxAddress;
        }
      ];
    }
  ];
}
