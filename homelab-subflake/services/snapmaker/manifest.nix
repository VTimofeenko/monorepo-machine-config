{ lib, serviceName, ... }:
{
  module = ./snapmaker.nix;

  # All endpoints are nginx relays on the service host towards the printer in
  # the IoT VLAN. The printer itself is only reachable from this host.
  endpoints = {
    web = {
      port = 8767;
      protocol = "https";
    };
    metrics = {
      port = 9101;
      protocol = "tcp";
    };
    # Internal camera's RTSP stream, pulled by frigate-indoors
    rtsp = {
      port = 8768;
      protocol = "tcp";
    };
    # json_exporter over Moonraker's object query, see `state`
    state-metrics = {
      port = 8769;
      protocol = "tcp";
    };
  };

  firewall = ./non-functional/firewall.nix;

  endpointsConfig = import ./non-functional/endpoints-config.nix;

  sslProxyConfig = import ./non-functional/ssl.nix { inherit serviceName; };

  # prometheus-klipper-exporter is a multi-target exporter, the printer's own
  # Moonraker is the target. `modules` must be repeated, not comma-separated.
  # `temperature` (all sensors from the temperature store, incl. extruder1-3)
  # is a separate exporter: it emits the same names as `printer_objects` for
  # extruder/heater_bed, and duplicates fail the whole scrape.
  observability.metrics =
    let
      mkProbe = modules: {
        endpoint = "metrics";
        path = "/probe?target=127.0.0.1:7125" + lib.concatMapStrings (it: "&modules=${it}") modules;
      };
    in
    {
      main = mkProbe [
        "printer_objects"
        "history"
        "process_stats"
        "directory_info"
      ];
      temperature = mkProbe [ "temperature" ];
      # Per-toolhead heatsink fans and loaded material, which the printer's
      # exporter does not cover
      state = {
        endpoint = "state-metrics";
        path =
          "/probe?target=" + lib.escapeURL (import ./non-functional/state-query.nix { inherit lib; }).url;
        impl = ./non-functional/state-metrics.nix;
        units = [ "prometheus-json-exporter.service" ];
      };
    };

  # The printer's own log files, followed over HTTP (`log-tail.nix`)
  observability.logging.units = [ "snapmaker-log-tail.service" ];

  observability.alerts.prometheusImpl = ./non-functional/alerts.nix;

  dashboard = {
    category = "Home";
    links = [
      {
        name = "Snapmaker U1";
        icon = "fluidd";
        description = "Multi-color 3D printer";
      }
    ];
  };

  # Moonraker on the printer. TODO: read `moonraker/api/request` once
  # `enable_moonraker_api` is on
  acl.mqtt.remote = [
    {
      topic = "moonraker/#";
      access = "write";
    }
  ];

  roamNodes = [
    "2b38073b-3e7d-4546-baf0-7207fe0010fb" # Snapmaker U1
  ];
}
