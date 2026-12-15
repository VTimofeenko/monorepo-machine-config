/**
  Follows the printer's log files into this host's journal, where the
  service's logging pipeline (`observability.logging.units`) picks them up.

  The firmware cannot ship logs, and changing the printer's syslog would not
  survive a reboot. Moonraker serves its `logs` root over HTTP with byte
  ranges, so this polls each file for bytes past the last offset, like
  `tail -F`. Moonraker trusts this host, and polling does not log anything
  on the printer.

  - Lines go out as `<name>: <line>`, only complete lines; offsets persist
    in the state directory, so restarts neither repeat nor skip.
  - First run starts at the end of each file, no backfill.
  - A file shorter than its offset has rotated: the rest of `rotated` (if
    given) is read first, then the new file from the start.
  - Printer off: requests fail (logged once), offsets stay, retried next
    round.
  - `drop`: periodic lines that only repeat what metrics already have.
*/
{ lib, pkgs, ... }:
let
  printer = lib.homelab.getHostInNetwork "snapmaker-u1" "iot";
  unit = "snapmaker-log-tail";

  files = [
    {
      name = "klippy";
      path = "klippylogs/klippy.log";
      rotated = "klippylogs/klippy.log.1";
      # Once a second: temperatures, MCU timing
      drop = "^Stats [0-9.]+:";
    }
    {
      name = "moonraker";
      path = "moonraker.log";
      rotated = null;
      # The printer has no internet: the announcements fetch fails every
      # few minutes
      drop = "_fetch_moonlight\\(\\)\\] - Failed to update subscription";
    }
    {
      # The touchscreen app
      name = "gui";
      path = "gui.log";
      rotated = "gui.log.0";
      drop = lib.concatStringsSep "|" [
        "\\{timer_1s_proc\\} run time:"
        "\\{timer_[0-9]+s_proc\\} LVGL free:"
        "\\{parse_proc_stat\\}"
        "\\{timer_update_temperature_proc\\}"
      ];
    }
  ];

  follower = pkgs.writers.writePython3 unit { } ''
    import json
    import os
    import re
    import sys
    import time
    import urllib.request

    BASE, CONFIG = sys.argv[1], sys.argv[2]
    STATE = os.environ["STATE_DIRECTORY"]
    INTERVAL = 10
    failing = set()

    with open(CONFIG) as f:
        FILES = json.load(f)
    for f in FILES:
        f["drop"] = re.compile(f["drop"])


    def size(path):
        req = urllib.request.Request(f"{BASE}/{path}", method="HEAD")
        with urllib.request.urlopen(req, timeout=10) as r:
            return int(r.headers["Content-Length"])


    def read(path, start, end=None):
        rng = f"bytes={start}-" + ("" if end is None else str(end))
        req = urllib.request.Request(f"{BASE}/{path}", headers={"Range": rng})
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.read()


    def emit(f, data):
        """Prints complete lines, returns how many bytes were consumed."""
        cut = data.rfind(b"\n") + 1
        for line in data[:cut].decode("utf-8", "replace").splitlines():
            if line.strip() and not f["drop"].search(line):
                print(f"{f['name']}: {line}", flush=True)
        return cut


    def offset_file(f):
        return os.path.join(STATE, f["name"])


    def follow(f):
        try:
            with open(offset_file(f)) as o:
                off = int(o.read())
        except (OSError, ValueError):
            off = None

        now = size(f["path"])
        if off is None:
            off = now
        elif now < off:
            if f["rotated"]:
                rest = read(f["rotated"], off)
                emit(f, rest if rest.endswith(b"\n") else rest + b"\n")
            off = 0
        if now > off:
            off += emit(f, read(f["path"], off, now - 1))

        with open(offset_file(f), "w") as o:
            o.write(str(off))


    while True:
        for f in FILES:
            # Printer off, rotation race: retried next round, logged once
            try:
                follow(f)
                if f["name"] in failing:
                    failing.discard(f["name"])
                    print(f"{f['name']}: tail recovered", file=sys.stderr)
            except Exception as e:
                if f["name"] not in failing:
                    failing.add(f["name"])
                    print(f"{f['name']}: tail failing: {e}", file=sys.stderr)
        time.sleep(INTERVAL)
  '';
in
{
  systemd.services.${unit} = {
    description = "Follow the Snapmaker's logs into the journal";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      ExecStart = "${follower} http://${printer.ipAddress}/server/files/logs ${pkgs.writeText "${unit}.json" (builtins.toJSON files)}";
      DynamicUser = true;
      StateDirectory = unit;
      Restart = "always";
      RestartSec = 30;
    };
  };
}
