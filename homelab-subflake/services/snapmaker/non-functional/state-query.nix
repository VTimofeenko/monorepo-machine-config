/**
  Moonraker object query behind `state-metrics.nix`, shared with the
  manifest (the URL is the scrape target).
*/
{ lib }:
rec {
  toolheads = lib.range 0 3;

  extruder = i: if i == 0 then "extruder" else "extruder${toString i}"; # Bit of jank there

  objects = [
    "print_task_config"
  ]
  ++ lib.concatMap (i: [
    (extruder i)
    "heater_fan e${toString i}_nozzle_fan"
  ]) toolheads;

  # Moonraker trusts the relay host, the exporter runs there
  # TODO: ACL
  url =
    let
      printer = lib.homelab.getHostInNetwork "snapmaker-u1" "iot";
    in
    "http://${printer.ipAddress}/printer/objects/query?"
    + (objects |> map (lib.replaceStrings [ " " ] [ "%20" ]) |> lib.concatStringsSep "&");
}
