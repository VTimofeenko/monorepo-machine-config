/**
  `srv.*` zone: services behind the SSL proxies get a `CNAME` to the proxy
  host.
*/
{ lib, ... }:
let
  zone = lib.homelab.getSettings.publicDomainName;
  inherit (lib.homelab.getManifest "auth-dns") srvLib;
in
{
  # TODO: When adding a second SSL proxy, revisit this and switch to A records.
  assertions = [
    {
      assertion = builtins.length (lib.homelab.hosts.getWithService "ssl-proxy") <= 1;
      message = "auth-dns: srv and metrics zones emit one CNAME per SSL proxy; with more than one proxy they must become A records.";
    }
  ];

  services.nsd.zones.${zone}.data =
    (lib.homelab.getManifest "ssl-proxy").srvLib.getProxiedServices
    |> map lib.homelab.services.get
    |> builtins.catAttrs "domain"
    # Future proof: do this for all SSL proxies
    |> (
      it:
      lib.mapCartesianProduct ({ a, b }: srvLib.mkCNAMERecord a b) {
        a = it;
        b =
          lib.homelab.hosts.getWithService "ssl-proxy"
          |> map (lib.flip lib.homelab.hosts.getFQDNInNetwork "lan"); # TODO: revisit "`lan`" here. I don't remember how exactly unbound views work with this
      }
    )
    |> lib.concatLines;
}
