/**
  Vaultwarden has no metrics; probe `/alive` through the shared blackbox
  exporter. The handler takes a DB connection, so it also fails when Postgres
  is unreachable.
*/
{ lib, ... }:
let
  serviceName = "vaultwarden";
  inherit (lib.homelab.getManifest serviceName) endpoints;
in
{
  services.homelab.blackbox.modules.vaultwarden_alive = {
    prober = "http";
    timeout = "5s";
    http.valid_status_codes = [ 200 ];
  };

  services.prometheus.scrapeConfigs = [
    {
      job_name = "${serviceName}-alive-probe";
      metrics_path = "/probe";
      params.module = [ "vaultwarden_alive" ];
      static_configs = [
        {
          targets = [
            "http://${lib.homelab.getServiceInnerIP serviceName}:${toString endpoints.web.port}/alive"
          ];
          labels = {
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
        {
          source_labels = [ "__param_target" ];
          target_label = "instance";
        }
        {
          target_label = "__address__";
          replacement = (lib.homelab.getSrvLib "prometheus").blackboxAddress;
        }
      ];
    }
  ];
}
