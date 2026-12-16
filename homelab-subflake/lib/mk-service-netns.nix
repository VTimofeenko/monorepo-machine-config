/**
  Gives a service its own `backbone-inner` identity by running its units in a
  dedicated network namespace.

  The WireGuard interface is created in the host's namespace and then moved
  into the service's one[1]. Its UDP socket stays on the host, the service only
  sees the tunnel. With `egress = "clearnet"` the default route goes to the
  hub, which forwards it to WAN. If the tunnel is down, there is no egress.

  Identity comes from data-flake: `<service>.network.backbone-inner`. Other
  hosts learn the peer through the `backbone-inner-net` trait.

  With `egressRules` the hub enforces an allowlist, filled as the service
  resolves through it; the namespace then resolves through the hub only.

  [1]: https://www.wireguard.com/netns/
*/
{
  serviceName,
  # systemd units to move into the namespace
  units ? [ serviceName ],
  # Sources (IPs/CIDRs) allowed to reach the service's ports, on top of the
  # SSL proxies. For services clients connect to directly (e.g. mqtt)
  inboundFrom ? [ ],
}:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  netName = "backbone-inner";
  net = lib.homelab.getNetwork netName;
  own = net.servicesInNetwork.${serviceName};
  hubName = "hydrogen";
  clearnet = (own.egress or null) == "clearnet";

  # Interface is created under a temporary name; `backbone-inner` is taken on
  # the host. Interface names are capped at 15 chars, hence the id
  tmpIfName = "bbi-srv-${lib.homelab.services.getId serviceName |> toString}";
  nsName = "srv-${serviceName}";

  # No keepalive: endpoints are static and the service's port is open on the
  # host, so either side can initiate a handshake
  mkPeerArgs =
    {
      pubKey,
      endpoint,
      allowedIPs,
    }:
    lib.escapeShellArgs [
      "peer"
      pubKey
      "endpoint"
      endpoint
      "allowed-ips"
      (lib.concatStringsSep "," allowedIPs)
    ];

  hostPeers =
    net.hostsInNetwork
    |> lib.mapAttrsToList (
      _: it:
      mkPeerArgs {
        inherit (it) pubKey;
        endpoint = "${lib.homelab.getHostIpInNetwork it.hostName "backbone"}:${toString net.port}";
        allowedIPs = [
          "${it.ipAddress}/32"
        ]
        ++ lib.optional (clearnet && it.hostName == hubName) "0.0.0.0/0";
      }
    );

  servicePeers =
    net.servicesInNetwork
    |> lib.filterAttrs (name: _: name != serviceName)
    |> lib.mapAttrsToList (
      _: it:
      mkPeerArgs {
        inherit (it) pubKey;
        endpoint = "${lib.homelab.getHostIpInNetwork it.onHost "backbone"}:${toString it.port}";
        allowedIPs = [ "${it.ipAddress}/32" ];
      }
    );

  inboundPorts =
    (lib.homelab.getManifest serviceName).endpoints
    |> lib.filterAttrs (_: it: it ? port && it.protocol != "udp")
    |> lib.mapAttrsToList (_: it: toString it.port);

  firewallRules = pkgs.writeText "${nsName}-netns.nft" ''
    table inet filter {
      chain input {
        type filter hook input priority 0; policy drop;
        ct state vmap { invalid : drop, established : accept, related : accept }
        iif "lo" accept
        meta l4proto { icmp, ipv6-icmp } accept
        ${lib.optionalString (inboundPorts != [ ]) ''
          iifname "${netName}" ip saddr { ${lib.concatStringsSep ", " (lib.unique (lib.homelab.getSSLProxyIPs ++ inboundFrom))} } tcp dport { ${lib.concatStringsSep ", " inboundPorts} } accept
        ''}
      }
    }
  '';

  # Other DNS servers' answers would not open the hub's allowlist
  dnsServers =
    if own ? egressRules then [ net.hostsInNetwork.${hubName}.ipAddress ] else net.dnsServers;
  resolvConf = pkgs.writeText "${nsName}-resolv.conf" (
    dnsServers |> map (it: "nameserver ${it}") |> lib.concatLines
  );

  # This teardown script should work on half-started service and prevent previous namespace
  # from holding the socket with "Address in use"
  teardown = pkgs.writeShellScript "${nsName}-netns-teardown" ''
    ${lib.getExe' pkgs.iproute2 "ip"} -n ${nsName} link del ${netName} 2>/dev/null || true
    ${lib.getExe' pkgs.iproute2 "ip"} link del ${tmpIfName} 2>/dev/null || true
    ${lib.getExe' pkgs.iproute2 "ip"} netns del ${nsName} 2>/dev/null || true
  '';
in
{
  systemd.services = {
    "netns-${nsName}" = {
      description = "Network namespace with own ${netName} identity for ${serviceName}";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      path = [
        pkgs.iproute2
        pkgs.wireguard-tools
        pkgs.nftables
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStopPost = teardown;
      };
      script = ''
        ${teardown}

        ip netns add ${nsName}
        ip link add ${tmpIfName} type wireguard
        ip link set ${tmpIfName} netns ${nsName}
        ip -n ${nsName} link set ${tmpIfName} name ${netName}

        ip netns exec ${nsName} wg set ${netName} \
          private-key ${config.age.secrets."${serviceName}-${netName}-wg".path} \
          listen-port ${toString own.port} \
          ${lib.concatStringsSep " \\\n  " (hostPeers ++ servicePeers)}

        ip -n ${nsName} addr add ${own.ipAddress}${net.settings.netmask} dev ${netName}
        ip -n ${nsName} link set ${netName} mtu 1380 up
        ip -n ${nsName} link set lo up
        ${lib.optionalString clearnet "ip -n ${nsName} route add default dev ${netName}"}

        ip netns exec ${nsName} nft -f ${firewallRules}
      '';
    };
  }
  // lib.genAttrs units (_: {
    bindsTo = [ "netns-${nsName}.service" ];
    after = [ "netns-${nsName}.service" ];
    serviceConfig = {
      NetworkNamespacePath = "/run/netns/${nsName}";
      # `/etc/resolv.conf` is a symlink into /run/systemd/resolve, so this
      # lands on the stub file there: hide only resolved's sockets, not the dir
      BindReadOnlyPaths = [ "${resolvConf}:/etc/resolv.conf" ];
      # glibc would otherwise resolve through the host's nscd/resolved sockets,
      # i.e. as the host. Without them it falls back to `dns` from resolv.conf
      InaccessiblePaths = [
        "-/run/nscd"
        "-/run/systemd/resolve/io.systemd.Resolve"
        "-/run/systemd/resolve/io.systemd.Resolve.Monitor"
      ];
    };
  });

  # Same view for `ip netns exec` (it binds /etc/netns/<ns>/*). Debugging from
  # there still goes through nscd though; use `nsenter` into the unit instead
  environment.etc."netns/${nsName}/resolv.conf".source = resolvConf;

  # Handshakes for the service arrive at the host
  networking.firewall.interfaces.backbone.allowedUDPPorts = [ own.port ];
}
