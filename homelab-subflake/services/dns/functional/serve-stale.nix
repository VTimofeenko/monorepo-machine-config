/**
  Serve stale answers (RFC 8767) when upstreams fail: try to refresh first,
  give the expired answer if that takes longer than the client timeout.

  Upstream timeouts and outages turn into stale answers instead of SERVFAIL for
  anything that was cached.
*/
{
  services.unbound.settings.server = {
    serve-expired = "yes";
    serve-expired-ttl = 86400; # How long past expiry an answer may still be served
    serve-expired-client-timeout = 1800; # ms to wait for a fresh answer before serving the stale one
  };
}
