/**
  Read-only MCP bridge for org-roam.
*/
{ writers, python3Packages }:
writers.writePython3Bin "emacs-mcp-broker" {
  libraries = [ python3Packages.mcp ];
  flakeIgnore = [
    "E501" # line length — the elisp-form strings are long by nature
  ];
} (builtins.readFile ./emacs_mcp_broker.py)
