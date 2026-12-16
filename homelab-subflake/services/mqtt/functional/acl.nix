/**
  Implements the `srv:mqtt` side of the ACLs declared by services.

  Principals are services that declare `acl.mqtt.remote` in their manifests
  (username = service name) plus the fixed ones below. Each needs the
  `mqtt-principal-<name>` secret (private-modules: `secrets/services/mqtt/`).

  Anonymous clients get `readwrite #`: listener-level `topic` lines come before
  the `user` blocks and only apply to anonymous clients, so authenticated
  ones are held to their own ACL.
*/
{ config, lib, ... }:
let
  fromManifests =
    lib.homelab.getManifests
    |> lib.filterAttrs (_: it: it.acl ? mqtt)
    |> lib.mapAttrs (_: it: it.acl.mqtt.remote);

  fixed = {
    admin = [
      {
        topic = "#";
        access = "readwrite";
      }
    ];
    # `mkDeploymentEvent` from the workstation
    # TODO: get this from somewhere. Deployer trait?
    deployer-workstation = [
      {
        topic = "homelab/deployments/#";
        access = "write";
      }
    ];

    # `../non-functional/logging.nix`
    vector = [
      {
        topic = "#";
        access = "read";
      }
    ];
  };

  principals = fromManifests // fixed;

  secretName = name: "mqtt-principal-${name}";
in
{
  assertions = [
    {
      assertion = lib.intersectAttrs fromManifests fixed == { };
      message = "mqtt: principals ${
        lib.intersectAttrs fromManifests fixed |> lib.attrNames |> toString
      } are both fixed and declared in a manifest";
    }
  ]
  ++ (
    principals
    |> lib.attrNames
    |> map (name: {
      assertion = config.age.secrets ? ${secretName name};
      message = "mqtt: principal `${name}` has no `${secretName name}` secret";
    })
  );

  # For logging & alerting
  services.mosquitto.logType = [ "all" ];

  services.mosquitto.listeners = [
    {
      port = (lib.homelab.getManifest "mqtt").endpoints.mqtt.port;
      # TODO: drop with `allow_anonymous` once all clients authenticate
      acl = [ "topic readwrite #" ];
      users =
        principals
        |> lib.mapAttrs (
          name: rules: {
            passwordFile = config.age.secrets.${secretName name}.path;
            acl = map (it: "${it.access} ${it.topic}") rules;
          }
        );
      settings = {
        allow_anonymous = true;
        # From `../non-functional/tls.nix`
        certfile = "/run/credentials/mosquitto.service/ssl-cert";
        keyfile = "/run/credentials/mosquitto.service/ssl-key";
      };
    }
  ];
}
