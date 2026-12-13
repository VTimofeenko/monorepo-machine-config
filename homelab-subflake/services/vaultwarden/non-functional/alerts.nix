{ serviceName, ... }:
{
  Error = [
    {
      title = "Vaultwarden is down";
      expr = ''absent(probe_success{resource="srv:${serviceName}"}) or probe_success{resource="srv:${serviceName}"} == 0'';
      description = "Vaultwarden /alive is failing. Either vaultwarden is down or it cannot get a database connection (check maindb).";
    }
  ];
}
