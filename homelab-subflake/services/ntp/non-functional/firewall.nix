{ lib, ... }:
let
  inherit (lib.homelab) getOwnHost getService;
  ownHost = getOwnHost;
in
{
  networking.firewall.interfaces =
    (getService "ntp").networkAccess
    |> map (network: ownHost.networks.${network}.adapter or network) # Resolve proper interface name
    |> map (interface: {
      "${interface}".allowedUDPPorts = [ 123 ];
    })
    |> lib.mergeAttrsList;
}
