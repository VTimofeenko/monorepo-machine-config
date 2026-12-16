{ config, ... }:
{
  systemd.services.mosquitto = {
    serviceConfig.LoadCredential = [
      "ssl-cert:${config.age.secrets.ssl-cert.path}"
      "ssl-key:${config.age.secrets.ssl-key.path}"
    ];
    # Credentials are copied at start, a reload would reread the old cert
    restartTriggers = [ (builtins.hashFile "sha256" config.age.secrets.ssl-cert.rekeyFile) ];
  };
}
