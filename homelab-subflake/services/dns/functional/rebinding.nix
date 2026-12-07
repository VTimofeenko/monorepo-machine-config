/**
  DNS rebinding protection: names from the internet may not resolve to
  private addresses. Own zones are exempt through `private-domain`; views are
  not filtered at all.

  Loopback is left out on purpose: Okta Verify (`*.authenticatorlocalprod.com`)
  resolves to 127.0.0.1 by design.
*/
{ lib, ... }:
{
  services.unbound.settings.server = {
    private-address = [
      "10.0.0.0/8"
      "172.16.0.0/12"
      "192.168.0.0/16"
      "169.254.0.0/16"
      "fd00::/8"
      "fe80::/10"
    ];
    private-domain = [
      lib.homelab.getSettings.publicDomainName
      "home.arpa"
    ];
  };
}
