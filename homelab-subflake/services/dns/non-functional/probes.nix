/**
  End-to-end resolution checks against every resolver.

  - `local`: a name in the own zone, answered by NSD
  - `external`: a name on the internet.
*/
{ lib, ... }:
let
  serviceName = "dns";
  inherit (lib.homelab.getSrvLib "prometheus") blackboxAddress;

  mkModule = queryName: {
    prober = "dns";
    timeout = "5s";
    dns = {
      query_name = queryName;
      query_type = "A";
      transport_protocol = "udp";
      preferred_ip_protocol = "ip4";
      valid_rcodes = [ "NOERROR" ];
      # NOERROR with no answer (NODATA) is a failure too
      validate_answer_rrs.fail_if_none_matches_regexp = [ ".*\tIN\tA\t.*" ];
    };
  };

  probes = {
    local = "ns1.${lib.homelab.getSettings.publicDomainName}";
    external = "example.com";
  };

  mkJob = kind: {
    job_name = "${serviceName}-${kind}-probe";
    metrics_path = "/probe";
    params.module = [ "dns_${kind}" ];
    static_configs =
      lib.homelab.services.getInstances serviceName
      |> map (instance: {
        targets = [ "${lib.homelab.getServiceInnerIP instance}:53" ];
        labels = {
          inherit instance;
          probe = kind;
          resource = "srv:${serviceName}";
          service = serviceName;
        };
      });
    relabel_configs = [
      {
        source_labels = [ "__address__" ];
        target_label = "__param_target";
      }
      {
        target_label = "__address__";
        replacement = blackboxAddress;
      }
    ];
  };
in
{
  services.homelab.blackbox.modules = lib.mapAttrs' (
    kind: queryName: lib.nameValuePair "dns_${kind}" (mkModule queryName)
  ) probes;

  services.prometheus.scrapeConfigs = probes |> lib.attrNames |> map mkJob;
}
