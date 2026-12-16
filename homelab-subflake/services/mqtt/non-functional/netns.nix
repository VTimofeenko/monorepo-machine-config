{ lib, ... }:
let
  inherit (lib.homelab) hosts services isInNetwork;

  # Services with `acl.mqtt` (see `../functional/acl.nix`). Their own identity
  # if they have one
  clientServiceIPs =
    lib.homelab.getManifests
    |> lib.filterAttrs (_: it: it.acl ? mqtt)
    |> lib.attrNames
    |> map services.getInnerIP;

  # `./logging.nix`: vector of this host, most likely running outside the netns.
  ownVectorIP = hosts.getInnerIP (services.get "mqtt").onHost;

  # `mqttui`, `deployment-event`
  # TODO: grab this somehow. Deployer trait?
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
        clientServiceIPs ++ [ ownVectorIP ] ++ map hosts.getInnerIP myMachines
        |> lib.unique
        # Moonraker on the printer itself; `srv:snapmaker` only pushes its config
        # TODO: grab non-service clients from somewhere. Host group? Host
        # manifests? Turn service into forward proxy?
        |> (it: it ++ [ (hosts.getIPInNetwork "snapmaker-u1" "iot") ]);
    })
  ];
}
