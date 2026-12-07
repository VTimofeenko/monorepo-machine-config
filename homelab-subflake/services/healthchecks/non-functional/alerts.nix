{ serviceName, ... }:
{
  Emergency = [
    {
      title = "Healthchecks is down";
      expr = ''absent(up{resource="srv:${serviceName}",probe=""}) or up{resource="srv:${serviceName}",probe=""} == 0'';
      description = "Cannot scrape healthchecks on actinium: the service, the VPS or the `backbone-inner` path to it is down.";
    }
  ];
  Error = [
    {
      title = "Backup check is down";
      expr = ''hc_check_up{resource="srv:${serviceName}",name=~".*-backup$"} == 0'';
      description = "Backup check `{{ $labels.name }}` is down in healthchecks.";
    }
  ];
}
