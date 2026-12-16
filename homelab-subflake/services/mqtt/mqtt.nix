{ pkgs, lib, ... }:
{
  imports = [
    ./non-functional/tls.nix # MQTT manages own TLS
    ./non-functional/netns.nix
  ];

  services.mosquitto = {
    enable = true;
    listeners = [
      {
        port = (lib.homelab.getManifest "mqtt").endpoints.mqtt.port;
        # TODO: implement ACLs (`acl` in manifests)
        acl = [ "pattern readwrite #" ];
        omitPasswordAuth = true;
        settings = {
          allow_anonymous = true;
          # From `./non-functional/tls.nix`
          certfile = "/run/credentials/mosquitto.service/ssl-cert";
          keyfile = "/run/credentials/mosquitto.service/ssl-key";
        };
      }
    ];
  };

  environment.systemPackages = [ pkgs.mqttui ];
}
