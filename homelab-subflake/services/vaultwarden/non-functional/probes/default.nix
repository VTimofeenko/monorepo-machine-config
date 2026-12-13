{ lib, ... }:
let
  inherit (lib.homelab.getManifest "vaultwarden") endpoints;
in
(lib.homelab.getSrvLib "prometheus").mkBackboneInnerFirewallRules {
  inherit lib;
  inherit (endpoints.web) port;
}
