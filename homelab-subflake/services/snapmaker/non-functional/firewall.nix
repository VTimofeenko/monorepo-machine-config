/**
  Punch a hole for RTSP relay
*/
{ lib, self, ... }:
let
  inherit (lib.homelab.getManifest "snapmaker") endpoints;
in
{
  imports = [
    (self.serviceModules.ssl-proxy.srvLib.mkBackboneInnerFirewallRules {
      inherit lib;
      ports = [ endpoints.web.port ];
    })
  ];

  networking.firewall.extraInputRules = ''
    iifname "backbone-inner" ip saddr ${lib.homelab.getServiceInnerIP "frigate-indoors"} tcp dport ${
      endpoints.rtsp.port |> toString
    } accept comment "frigate-indoors pulls the printer camera"
  '';
}
