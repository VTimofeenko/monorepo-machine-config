{ lib, pkgs, ... }:
{
  services.vector.settings = {
    sources.mqtt = {
      type = "mqtt";
      host = lib.homelab.getServiceFqdn "mqtt";
      port = (lib.homelab.getManifest "mqtt").endpoints.mqtt.port;
      topic = "#";
      tls = {
        enabled = true;
        # WARN: Must be set: without it the root store is empty and the source
        # silently retries in a tight loop. Not `ca-bundle.crt`: its OpenSSL
        # `TRUSTED CERTIFICATE` blocks fail the parse ("no start line")
        ca_file = "${pkgs.cacert}/etc/ssl/certs/ca-no-trust-rules-bundle.crt";
      };
    };

    transforms.mqtt-formatted = {
      type = "remap";
      inputs = [ "mqtt" ];
      source = ''
        # Drop snapshots, not needed for debugging
        if ends_with(string!(.topic), "/snapshot") {
            abort
        }

        .payload = .message
        .timestamp = .timestamp || now()

        # Ensure values match the CH table types
        .qos = int!(.qos || 0)
        .retain = int!(.retain || 0)

        # Clean up internal Vector fields before sending
        del(.message)
        del(.source_type)

      '';
    };
  };
}
