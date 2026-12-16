{ lib, ... }:
let
  inherit (lib.homelab) hosts services isInNetwork;

  # Hosts of today's clients
  # TODO: derive from `acl.mqtt` in the manifests
  clientServices = [
    "mqtt" # vector, `./logging.nix`
    "home-assistant"
    "frigate-notify"
    "frigate"
    "frigate-indoors"
    "rethink"
  ];

  # `mqttui`, `deployment-event`
  myMachines =
    hosts.getAll
    |> lib.filterAttrs (
      name: it: builtins.elem "myMachines" it.groups && isInNetwork name "backbone-inner"
    )
    |> lib.attrNames;
in
{
  imports = [
    (lib.localLib.mkServiceNetns {
      serviceName = "mqtt";
      units = [ "mosquitto" ];
      inboundFrom =
        (clientServices |> map services.get |> map (it: it.onHost)) ++ myMachines
        |> lib.unique
        |> map hosts.getInnerIP
        |> (it: it ++ [ (hosts.getIPInNetwork "snapmaker-u1" "iot") ]);
    })
  ];
}
