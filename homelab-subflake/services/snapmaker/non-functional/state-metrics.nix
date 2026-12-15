/**
  Per-toolhead state the printer's own klipper exporter does not export,
  from Moonraker's object query via `json_exporter`:

  - `snapmaker_nozzle_{temperature,target}{toolhead}`
  - `snapmaker_nozzle_fan_{rpm,speed}{toolhead}`: the heatsink fan
    (`heater_fan eN_nozzle_fan`), runs while the nozzle is above 50°C
  - `snapmaker_toolhead_filament_info{toolhead,material,sub_type,vendor,loaded}`:
    what is assigned to the toolhead, from `print_task_config`; `loaded` is
    whether filament is actually in it

  Runs on the relay host. The query (`./state-query.nix`) is the scrape
  target, set in the manifest.
*/
{ lib, pkgs, ... }:
let
  inherit (import ./state-query.nix { inherit lib; }) toolheads extruder;
  endpoint = (lib.homelab.getManifest "snapmaker").endpoints.state-metrics;
  status = ".result.status";

  forToolhead =
    i:
    let
      t = toString i;
    in
    [
      {
        name = "snapmaker_nozzle";
        type = "object";
        path = "{${status}.${extruder i}}";
        labels.toolhead = t;
        values = {
          temperature = "{.temperature}";
          target = "{.target}";
        };
      }
      {
        name = "snapmaker_nozzle_fan";
        type = "object";
        # Object names have a space; escaped is the only form jsonpath takes
        path = "{${status}.heater_fan\\ e${t}_nozzle_fan}";
        labels.toolhead = t;
        values = {
          rpm = "{.rpm}";
          speed = "{.speed}";
        };
      }
      {
        name = "snapmaker_toolhead_filament";
        type = "object";
        path = "{${status}.print_task_config}";
        labels = {
          toolhead = t;
          material = "{.filament_type[${t}]}";
          sub_type = "{.filament_sub_type[${t}]}";
          vendor = "{.filament_vendor[${t}]}";
          loaded = "{.filament_exist[${t}]}";
        };
        values.info = 1;
      }
    ];
in
{
  services.prometheus.exporters.json = {
    enable = true;
    listenAddress = lib.homelab.getOwnIpInNetwork "backbone-inner";
    inherit (endpoint) port;
    configFile = pkgs.writeText "snapmaker-state.json" (
      builtins.toJSON { modules.default.metrics = lib.concatMap forToolhead toolheads; }
    );
  };
}
