{ lib, ... }:
{
  module = ./mqtt.nix;

  srvLib = import ./srv-lib.nix { inherit lib; };

  endpoints.mqtt = {
    port = 8883;
    protocol = "tcp";
  };

  observability = {
    logging = {
      impl = ./non-functional/logging.nix;
      units = [ "mosquitto.service" ];
    };
  };
}
