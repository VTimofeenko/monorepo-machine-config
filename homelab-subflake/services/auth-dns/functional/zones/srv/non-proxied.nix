/**
  `srv.*` zone: services that terminate their own SSL get a `CNAME` to their
  host.

  - Certain services (NTP, etc.) need to be in LAN so they can serve non-VPN
    clients. They have `"lan"` in `networkAccess`.
  - Other services don't need to be in LAN, they are accessible only over VPN.
  - If a service is present in both and handles its own termination – LAN wins
    for non-VPN clients, but unbound (`dns`) should handle the split view.

  See also for services with their own `backbone-inner` identity and TLS:
  `./identity-and-tls.nix`.
*/
{ lib, ... }:
let
  zone = lib.homelab.getSettings.publicDomainName;
  inherit (lib.homelab.getManifest "auth-dns") srvLib;
in
{
  services.nsd.zones.${zone}.data =
    srvLib.getNonProxiedServices
    |> lib.filterAttrs (n: _: !lib.homelab.services.hasOwnIdentity n)
    |> lib.mapAttrsToList (
      _: v:
      let
        targetNet = if builtins.elem "lan" v.networkAccess then "lan" else "backbone-inner";
      in
      srvLib.mkCNAMERecord v.domain (v.onHost |> lib.flip lib.homelab.hosts.getFQDNInNetwork targetNet)
    )
    |> lib.concatLines;
}
