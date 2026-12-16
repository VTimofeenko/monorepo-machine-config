/**
  SOA/NS here. Must use `mkBefore` to be, well, the header.
*/
{ lib, ... }:
let
  zone = lib.homelab.getSettings.publicDomainName;
  inherit (lib.homelab.getManifest "auth-dns") srvLib;
in
{
  services.nsd.zones.${zone}.data = lib.mkBefore (
    srvLib.mkZoneBase {
      domain = zone;
      nameserverIPs = "lan" |> lib.homelab.getNetwork |> builtins.getAttr "dnsServers";
    }
  );
}
