/**
  Nudges some clients to force local DNS
*/
{
  services.unbound.settings.server.local-zone = [
    ''"mask.icloud.com." always_nxdomain'' # iCloud private relay
    ''"mask-h2.icloud.com." always_nxdomain'' # iCloud private relay
    ''"use-application-dns.net." always_nxdomain'' # Firefox DoH
  ];
}
