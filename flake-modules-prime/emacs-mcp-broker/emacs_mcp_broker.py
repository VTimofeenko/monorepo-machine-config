"""emacs-mcp-broker — read-only MCP bridge onto org-roam.

Runs on the host, outside any kanim-haws sandbox — never bound into bwrap.
Sandboxes reach it over the loopback network namespace they already share
(`--share-net` in spawn), via `streamable-http`, so no socket needs to be
punched into the sandbox at all (see the security discussion in
kanim-haws's nix/spawn.nix masking comment: this is the whole reason that
daemon sockets stay masked out).

Every tool below is a *fixed* operation with parameters substituted through
`elisp_str` (never string-formatted straight into the form) — there is no
arbitrary-eval tool here, deliberately. Each query result is written to a
scratch file via Emacs's own `write-region` and read back, rather than
parsed from emacsclient's -e stdout, because the printed representation of
an elisp value is not JSON and round-tripping through a real JSON encoder
on the Emacs side (`json-serialize`) avoids re-inventing that parser here.
"""

import json
import os
import subprocess
import tempfile

from mcp.server.fastmcp import FastMCP

BROKER_HOST = os.environ.get("KANIM_MCP_HOST", "127.0.0.1")
BROKER_PORT = int(os.environ.get("KANIM_MCP_PORT", "8765"))

mcp = FastMCP("emacs-org-roam", host=BROKER_HOST, port=BROKER_PORT)


def elisp_str(value: str) -> str:
    """Escape a Python string as an elisp string literal, quotes included."""
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def emacs_query(value_expr: str):
    """Evaluate an elisp expression on the daemon, return its JSON-decoded
    result. `value_expr` must evaluate to something json-serialize accepts
    (an alist/vector/string/number) — wrapped in `apply #'vector` at each
    call site for list results, since json-serialize can't tell an empty
    list from nil/false."""
    fd, out_path = tempfile.mkstemp(prefix="kanim-mcp-", suffix=".json")
    os.close(fd)
    try:
        out_lit = elisp_str(out_path)
        # coding-system-for-write pinned to utf-8-unix: node content can
        # contain arbitrary multibyte chars (em-dashes, smart quotes, ...),
        # and write-region with no coding system forced asks interactively
        # which one to use the moment it meets one it's unsure about —
        # blocking the whole daemon on a minibuffer prompt this broker never
        # shows anyone, hanging every subsequent emacsclient call too.
        form = (
            f"(let ((coding-system-for-write 'utf-8-unix)) "
            f"(with-temp-buffer (insert (json-serialize {value_expr})) "
            f"(write-region (point-min) (point-max) {out_lit})))"
        )
        # No --socket-name: emacsclient resolves the daemon socket the same
        # way Emacs does ($XDG_RUNTIME_DIR/emacs, else $TMPDIR/emacs<uid>
        # on macOS), and honours $EMACS_SOCKET_NAME as an override.
        proc = subprocess.run(
            ["emacsclient", "-e", form],
            capture_output=True,
            text=True,
            timeout=10,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"emacsclient failed: {proc.stderr.strip()}")
        with open(out_path, "r") as f:
            data = f.read()
        return json.loads(data) if data else None
    finally:
        try:
            os.unlink(out_path)
        except OSError:
            pass


@mcp.tool()
def search_nodes(query: str) -> list[dict]:
    """Search org-roam node titles (case-insensitive substring match)."""
    pattern = elisp_str(f"%{query}%")
    expr = (
        "(apply #'vector (mapcar (lambda (row) "
        "(list (cons 'id (nth 0 row)) (cons 'title (nth 1 row)) (cons 'file (nth 2 row)))) "
        f"(org-roam-db-query [:select [id title file] :from nodes :where (like title $s1)] {pattern})))"
    )
    return emacs_query(expr) or []


@mcp.tool()
def get_node(id: str) -> dict:
    """Get a node's title, file, tags, and full file content by id.

    Note: returns the *whole file*'s content, not just this node's own
    subtree — fine for the common one-node-per-file style, imprecise for a
    file with multiple headline nodes."""
    id_lit = elisp_str(id)
    expr = (
        f"(let* ((id {id_lit}) "
        f"(row (car (org-roam-db-query [:select [id title file] :from nodes :where (= id $s1)] id))) "
        f"(tags (mapcar #'car (org-roam-db-query [:select [tag] :from tags :where (= node-id $s1)] id)))) "
        "(if (not row) (list (cons 'error \"not found\")) "
        "(list (cons 'id (nth 0 row)) (cons 'title (nth 1 row)) (cons 'file (nth 2 row)) "
        "(cons 'tags (apply #'vector tags)) "
        "(cons 'content (with-temp-buffer (insert-file-contents (nth 2 row)) (buffer-string))))))"
    )
    return emacs_query(expr) or {"error": "no response"}


@mcp.tool()
def get_backlinks(id: str) -> list[dict]:
    """Get nodes that link to this node id via an [[id:...]] link."""
    id_lit = elisp_str(id)
    expr = (
        "(apply #'vector (mapcar (lambda (row) "
        "(list (cons 'id (nth 0 row)) (cons 'title (nth 1 row)) (cons 'file (nth 2 row)))) "
        "(org-roam-db-query [:select [nodes:id nodes:title nodes:file] :from links "
        ":left-join nodes :on (= links:source nodes:id) "
        f":where (and (= links:dest $s1) (= links:type \"id\"))] {id_lit})))"
    )
    return emacs_query(expr) or []


@mcp.tool()
def list_files() -> list[str]:
    """List every .org file under org-roam-directory, relative paths."""
    expr = (
        "(apply #'vector (mapcar (lambda (f) (file-relative-name f org-roam-directory)) "
        '(directory-files-recursively org-roam-directory "\\\\.org\\\\\'")))'
    )
    return emacs_query(expr) or []


if __name__ == "__main__":
    mcp.run(transport="streamable-http")
