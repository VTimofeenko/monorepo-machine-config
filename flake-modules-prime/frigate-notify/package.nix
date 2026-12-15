/**
  A forked version of `frigate-notify` that adds a few features and removes Olm dependency.
*/
{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

buildGoModule rec {
  pname = "frigate-notify";
  version = "0.5.5";

  src = fetchFromGitHub {
    owner = "VTimofeenko";
    repo = pname;
    rev = "1c5f6bb92e4c3df5ce3931534397812686bd080a";
    hash = "sha256-zuBffLXhiIswl+zyV9nBsDt6AcVFQB9VA85D5wAQbmw=";
  };

  vendorHash = "sha256-rS4g6N9GVgGiV1pdJzH0rnOPhgF46ewOAX6oVG4Zoqs=";

  doCheck = false; # it tries to perform some tests that require frigate

  meta = with lib; {
    description = "A simple app designed to send notifications from Frigate NVR to your favorite platforms";
    homepage = "https://github.com/0x2142/frigate-notify";
    license = licenses.mit;
    mainProgram = "frigate-notify";
    maintainers = with maintainers; [ vtimofeenko ];
  };
}
