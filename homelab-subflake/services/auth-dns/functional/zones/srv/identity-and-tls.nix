/**
  `srv.*` zone: services that terminate their own SSL and have their own
  `backbone-inner` identity (`mkServiceNetns`, e.g. `mqtt`) get an `A` record
  with that identity's IP. Their host does not serve them; LAN/IoT clients
  reach them through the gateway.

  Behind the SSL proxies they are covered by `./ssl-proxied.nix`.
*/
{ lib, ... }:
let
  zone = lib.homelab.getSettings.publicDomainName;
  inherit (lib.homelab.getManifest "auth-dns") srvLib;
in
{
  services.nsd.zones.${zone}.data =
    srvLib.getNonProxiedServices
    |> lib.filterAttrs (n: _: lib.homelab.services.hasOwnIdentity n)
    |> lib.mapAttrsToList (n: v: srvLib.mkARecord v.domain (lib.homelab.services.getInnerIP n))
    |> lib.concatLines;
}
