{ serviceName, ... }:
{
  Emergency = [
    {
      title = "SSL proxy service down";
      expr = ''absent(up{resource="srv:${serviceName}"}) or up{resource="srv:${serviceName}"} == 0'';
    }
  ];
  Warning = [
    {
      title = "SSL proxy upstream errors";
      expr = ''rate(ssl_proxy_nginx_http_requests_total{resource="srv:${serviceName}",result!="2xx_3xx_success",domain!~".+[.]metrics[.].+"}[5m]) > 0.01'';
      # Metrics vhosts are excluded: failed scrapes already show up as `up == 0`
      description = "More than 0.01 non-successful proxied requests/s (~1 per 100s) over 5 minutes";
    }
  ];
}
