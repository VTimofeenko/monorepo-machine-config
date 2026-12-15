/**
  Printer-side configuration, as `<path in Moonraker "config" root> = <content>`.

  Pushed by `snapmaker-push`. Moonraker and Klipper includes managed here
  are prefixed with one of `managedPrefixes`; stale ones with those prefixes
  get removed on push.
*/
{ lib, relayHostIP }:
let
  inherit (lib.homelab) getServiceFqdn;

  # Moonraker/Klipper INI flavor: `key: value`, lists as indented lines
  toCfg = lib.generators.toINI {
    mkKeyValue =
      k: v:
      let
        mkValue = it: if lib.isBool it then lib.boolToString it else toString it;
      in
      if lib.isList v then
        "${k}:" + lib.concatMapStrings (it: "\n    ${mkValue it}") v
      else
        "${k}: ${mkValue v}";
  };

  # Printer ships Apprise 2.x which defaults to sending the key in a header
  # (`version=2`); apprise-api 1.x only reads it from the path.
  # Fetched by Moonraker on the printer itself, forwarded as an attachment
  snapshot = "http://127.0.0.1/webcam/snapshot.jpg";

  fluiddUrl = "https://${getServiceFqdn "snapmaker"}";

  appriseUrl = key: "apprises://${getServiceFqdn "apprise"}/${key}?version=1";
  # The firmware auto-includes `extended/{moonraker,klipper}/*.cfg`
  managedPrefix = "extended/moonraker/50-nix-";
  klipperPrefix = "extended/klipper/50-nix-";

  ledTimeoutMinutes = 15;
in
{
  managedPrefixes = [
    managedPrefix
    klipperPrefix
  ];

  files = {
    # Full replacement of the firmware's file. Options not listed here use the
    # firmware defaults. Changing this file requires a reboot.
    "extended/extended2.cfg" = toCfg {
      web = {
        frontend = "fluidd";
        firmware_config = true;
        remote_screen = false;
      };
      camera = {
        internal = "paxx12";
        usb = "none";
        rtsp = true;
      };
      remote_access = {
        ssh = false;
        vpn = "none";
        cloud = "none";
      };
      monitoring.klipper_exporter = ":9101";
      spoolman = {
        host = "https://${getServiceFqdn "spoolman"}";
        force_generic_vendor = false;
      };
    };

    # Overrides the stock [authorization] which trusts all private ranges.
    # Everything non-local goes through the relay host.
    "${managedPrefix}authorization.cfg" = toCfg {
      authorization = {
        trusted_clients = [
          "127.0.0.0/8"
          "::1/128"
          "${relayHostIP}/32"
        ];
        cors_domains = [
          "*://localhost"
          "*://localhost:*"
          "https://${getServiceFqdn "snapmaker"}"
        ];
      };
    };

    # Publishes print state to the broker for HA, which switches the
    # frigate-indoors camera. Snapmaker's fork ignores `instance_name`, the
    # prefix is always `moonraker/`:
    # - `moonraker/klipper/state/print_stats/state`: {"eventtime", "value"},
    #   retained
    # - `moonraker/notification`: retained {"server": "online"|"offline"}
    #   (also the last will), plus every JSON-RPC notification
    "${managedPrefix}mqtt.cfg" = toCfg {
      mqtt = {
        address = getServiceFqdn "mqtt";
        port = (lib.homelab.getManifest "mqtt").endpoints.mqtt.port;
        enable_tls = true;
        client_id = "snapmaker";
        # The MQTT API skips Moonraker's authorization: with an anonymous
        # broker anyone could send gcode. Revisit with broker ACLs.
        enable_moonraker_api = false;
        publish_split_status = true;
        status_objects = [ "print_stats=state" ];
      };
    };

    # Overrides the firmware's WebRTC default: WebRTC media goes over UDP
    # directly to the printer, which only the relay host can reach. The
    # player fetches H.264 over plain HTTP, so it works through the proxy.
    "${managedPrefix}webcam.cfg" = toCfg {
      "webcam case" = {
        service = "iframe";
        stream_url = "/webcam/player";
        target_fps = 15;
      };
    };

    "${managedPrefix}notifier.cfg" = toCfg {
      "notifier print_complete" = {
        url = appriseUrl "ntfy-fyi-default";
        events = "complete";
        title = "Snapmaker U1";
        body = "Finished {event_args[1].filename} ${fluiddUrl}";
      };
      "notifier print_attention" = {
        url = appriseUrl "ntfy-fyi-high";
        attach = snapshot;
        # Firmware exceptions (e.g. "No trigger on y after full movement") end
        # the job as `cancelled`, not `error`. Manual cancels notify too.
        events = "error, paused, cancelled";
        title = "Snapmaker U1 needs attention";
        # `exception` is Snapmaker's addition to print_stats, e.g.
        # {id: 528, message: "No trigger on y after full movement", ...}
        body = "{event_args[1].filename}: {event_name} {event_args[1].message} {event_args[1].exception.message|default('')} ${fluiddUrl}";
      };
    };

    # Chamber light off after `ledTimeoutMinutes` on without a print running,
    # however it was turned on (print hook, screen, Fluidd). Ticks every
    # minute; a print in progress resets the count.
    "${klipperPrefix}led-timeout.cfg" = ''
      [gcode_macro _LED_TIMEOUT]
      variable_minutes_on: 0
      gcode:
          {% set on = printer["led cavity_led"].color_data[0]|sum > 0 %}
          {% set busy = printer.print_stats.state in ["printing", "paused"] %}
          {% set n = minutes_on + 1 if on and not busy else 0 %}
          {% if n >= ${toString ledTimeoutMinutes} %}
              SET_LED LED=cavity_led RED=0 GREEN=0 BLUE=0 WHITE=0
              {% set n = 0 %}
          {% endif %}
          SET_GCODE_VARIABLE MACRO=_LED_TIMEOUT VARIABLE=minutes_on VALUE={n}

      [delayed_gcode _led_timeout_tick]
      initial_duration: 60
      gcode:
          UPDATE_DELAYED_GCODE ID=_led_timeout_tick DURATION=60
          _LED_TIMEOUT
    '';
  };
}
