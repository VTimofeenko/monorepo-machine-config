{
  fetchFromGitHub,
  stdenv,
}:
stdenv.mkDerivation {
  pname = "dashboard-icons";
  version = "0-unstable-2026-12-02";

  src = fetchFromGitHub {
    owner = "homarr-labs";
    repo = "dashboard-icons";
    rev = "a3b1928ca23eb004d33577c7473474aeb0d58bef";
    hash = "sha256-wJUMkzuhnFA/KKwZpZwKfjY3Jdj716rAK+0qck+Q85s=";
  };

  dontBuild = true;

  installPhase = ''
    dirs=( png svg )

    for dir in "''${dirs[@]}"; do
      mkdir -p "$out/$dir"
      cp -R "$src/$dir/"/* "$out/$dir"
    done
  '';

  meta = {
    description = "A set of dashboard icons";
    homepage = "https://github.com/homarr-labs/dashboard-icons";
  };
}
