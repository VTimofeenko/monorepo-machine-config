{ serviceName, ... }:
let
  sel = ''resource="srv:${serviceName}"'';

  cavity = ''klipper_temperature_sensor_temperature{${sel},sensor="cavity"}'';

  # Above `heater_fan`'s 50°C switch-on: the heatsink fan must be spinning
  hot = ''snapmaker_nozzle_temperature{${sel}} > 60'';

  /**
    Heat creep: the heat break gets warm enough to soften filament above
    the melt zone. Two ways in on this printer (per toolhead, from
    `state-metrics.nix`):

    - The toolhead's heatsink fan not spinning while its nozzle is hot,
      whatever the material
    - A hot chamber, per loaded material. It weakens the heatsinks of
      active and standby toolheads (parked heads idle at 70-165°C), and
      softens filament sitting in cold parked heads. Like
      `srv:prusa-exporter`, but the material comes from the printer's own
      `print_task_config`: any toolhead with that material loaded counts.

    No heat creep failure so far (2026-12). A PETG job with PLA supports
    (bed 80, PETG head at 255, PLA head at 220) climbed to 51 in an hour
    without trouble on either head, until the top hatch came off. Plain PLA
    jobs logged 36-41, but at least some ran with the hatch off, so
    hatch-on numbers are not known yet. The PLA limits sit above 51 and
    approach PLA's softening point (~55-60); PETG softens ~80, its limits
    are a margin above the PLA ones. The `cavity` sensor's location is
    unknown; revisit after a few hatch-on prints or a real failure.

  */
  materials = {
    PLA = {
      warn = 52;
      crit = 55;
    };
    PETG = {
      warn = 60;
      crit = 65;
    };
  };

  mkChamberAlert =
    {
      material,
      limit,
      for,
      what,
    }:
    {
      title = "Snapmaker chamber temp ${material} heat creep ${what}";
      expr = ''
        ${cavity} > ${toString limit}
        and on() count(snapmaker_toolhead_filament_info{${sel},material=~"${material}.*",loaded="true"}) > 0
      '';
      description = "Snapmaker chamber above ${toString limit}°C for ${for} with ${material} loaded — heat creep ${what}. Open the hood or slow down.";
      inherit for;
    };

  chamberAlerts =
    what: level: for:
    builtins.attrNames materials
    |> map (
      material:
      mkChamberAlert {
        inherit material for what;
        limit = materials.${material}.${level};
      }
    );
in
{
  # The printer being off is fine. Losing it with a job in flight is not:
  # `total_duration` advances through the whole job (incl. heat-up, pauses),
  # its last observed step tells whether a job was running when scrapes
  # stopped.
  Alert = [
    {
      title = "Snapmaker offline while printing";
      expr = ''last_over_time(idelta(klipper_print_total_duration{${sel}}[1m])[1h:]) > 0 unless on() up{${sel},exporter="main"} == 1'';
      for = "2m";
    }
  ];

  Warning = chamberAlerts "risk" "warn" "10m";

  Critical = [
    {
      title = "Snapmaker heatsink fan stopped on a hot toolhead";
      expr = ''${hot} and on(toolhead) snapmaker_nozzle_fan_rpm{${sel}} == 0'';
      description = "Toolhead {{ $labels.toolhead }} is above 60°C but its heatsink fan is not spinning — heat creep and a clog follow quickly.";
      for = "1m";
    }
  ]
  ++ chamberAlerts "imminent" "crit" "5m";
}
