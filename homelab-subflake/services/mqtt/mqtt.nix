{ pkgs, ... }:
{
  imports = [
    ./functional/acl.nix # The listener and its users
    ./non-functional/tls.nix # MQTT manages own TLS
    ./non-functional/netns.nix
  ];

  services.mosquitto.enable = true;

  environment.systemPackages = [ pkgs.mqttui ];
}
