/**
  Informational records for services go here. `dig txt _i.<srvName>`
*/
{ lib, ... }:
let
  zone = lib.homelab.getSettings.publicDomainName;
  inherit (lib.homelab.getManifest "auth-dns") srvLib;
in
{
  services.nsd.zones.${zone}.data =
    srvLib.getSrvZoneServices
    |> lib.mapAttrsToList (
      n: v: srvLib.mkRecord "TXT" "_i.${v.domain or n}" ''"real-host=${v.onHost}"''
    )
    |> lib.concatLines;
}
