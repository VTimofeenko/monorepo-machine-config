{ serviceName, lib, ... }:
let
  host = lib.homelab.getServiceHost serviceName;
  fsDiskLabel = ''mountpoint="/var/lib/restic", host="${host}"'';
  snapshotWrites = ''rest_server_blob_write_total{resource="srv:${serviceName}", type="snapshots"}'';
  window = "30h";
  windowSeconds = 30 * 3600;
in
{
  Alert = [
    {
      title = "Restic service down";
      expr = ''absent(up{resource="srv:${serviceName}"}) or up{resource="srv:${serviceName}"} == 0'';
    }
  ];
  Warning = [
    {
      title = "Disk almost full";
      expr = "(node_filesystem_avail_bytes{${fsDiskLabel}} / node_filesystem_size_bytes{${fsDiskLabel}}) * 100 < 10";
      grafanaDashboardId = "ec51fd06-a034-4271-90e3-62d95310044a";
    }
    {
      title = "No backup snapshots in 30h";
      # rest-server creates the per-repo counters lazily, so after a restart each series is born
      # at 1 and `increase()` can't see that first write. If the server started within the window
      # and any counter is > 0, a snapshot was written since the restart.
      expr = ''
        (sum(increase(${snapshotWrites}[${window}])) == 0 or absent_over_time(${snapshotWrites}[${window}]))
        unless on() (
          (time() - max(process_start_time_seconds{resource="srv:${serviceName}", exporter="main"}) < ${toString windowSeconds})
          and on() (sum(${snapshotWrites}) > 0)
        )
      '';
      grafanaDashboardId = "ec51fd06-a034-4271-90e3-62d95310044a";
    }
  ];
}
