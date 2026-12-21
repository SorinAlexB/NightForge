"""Loopback-only project console. No command execution endpoint."""

import secrets
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

from . import core as c
from .orchestration import totals


def summary(s):
    from .cli import status

    data = c.read(s.profile)
    s.data = data
    rows = []
    for t in s.tasks():
        row = dict(
            id=t["id"],
            objective=t["objective"],
            kind=t["kind"],
            criteria=t["acceptance_criteria"],
            depends=t.get("depends_on", []),
            scope=t.get("non_goals", []),
            commands=c.checks(s, t),
            attempts=t["max_attempts"],
            timeout=t["timeout_seconds"],
            state=status(s, t),
            checks=[
                {k: r.get(k) for k in ("check", "status", "duration", "comparison")}
                for r in t["runs"]
            ],
            reviews=t["reviews"],
            created=t["created"],
            **totals(t),
        )
        row["revision"] = c.digest(c.dump(row).encode())
        rows.append(row)
    return dict(
        name=s.root.name,
        level=data["level"],
        lessons=data["lessons"],
        rows=rows,
        paused=(c.home_path() / "STOP").exists(),
        routines=list(data.get("routines", {})),
        budget=data.get("budget"),
    )


def server(s):
    token = secrets.token_urlsafe(32)

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def send(self, body, code=200, kind="application/json"):
            payload = body.encode()
            self.send_response(code)
            self.send_header("Content-Type", kind + "; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header(
                "Content-Security-Policy",
                "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'",
            )
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

        def allowed(self):
            return (
                self.headers.get("Host") == f"127.0.0.1:{self.server.server_port}"
                and self.headers.get("X-Console") == token
            )

        def do_GET(self):
            if (
                self.path == "/"
                and self.headers.get("Host") == f"127.0.0.1:{self.server.server_port}"
            ):
                html = (
                    Path(__file__)
                    .with_name("console.html")
                    .read_text()
                    .replace(
                        "<!--mark-->", Path(__file__).with_name("mark.svg").read_text()
                    )
                )
                return self.send(html, kind="text/html")
            if self.path != "/state" or not self.allowed():
                return self.send("{}", 403)
            try:
                return self.send(c.dump(summary(s)))
            except (OSError, c.Error, ValueError):
                return self.send("{}", 409)

        def do_POST(self):
            import json
            from argparse import Namespace

            from .cli import task_op

            if self.path != "/approve" or not self.allowed():
                return self.send("{}", 403)
            try:
                size = int(self.headers.get("Content-Length", "0"))
                c.require(0 < size <= 1024, "Invalid request")
                data = json.loads(self.rfile.read(size))
                c.require(isinstance(data, dict), "Invalid request")
                session = c.Session(s.root)
                try:
                    row = next(
                        (
                            x
                            for x in summary(session)["rows"]
                            if x["id"] == data.get("id")
                        ),
                        None,
                    )
                    c.require(
                        row
                        and row["state"] == "draft"
                        and row["revision"] == data.get("revision"),
                        "Refresh draft",
                    )
                    task_op(session, Namespace(op="approve", task=row["id"]))
                finally:
                    session.lock.close()
                return self.send("{}")
            except (OSError, ValueError, c.Error):
                return self.send("{}", 409)

    web = HTTPServer(("127.0.0.1", 0), Handler)
    web.url = f"http://127.0.0.1:{web.server_port}/#{token}"
    return web


def serve(s):
    s.lock.close()
    with server(s) as web:
        print(web.url, flush=True)
        try:
            web.serve_forever()
        except KeyboardInterrupt:
            return {"status": "closed"}
