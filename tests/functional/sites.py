"""Fictitious local test sites served on 127.0.0.1 (one origin per site).

Every site has its own colour, title and generated PNG favicon so that tab
cards, favicons in the search bubble and the site colour sampling can be
checked without any real or personal data.
"""
from __future__ import annotations

import struct
import threading
import time
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

SITES = [
    # id, title, rgb (page header), favicon rgb
    ("nimbus", "Atelier Nimbus", (36, 99, 235), (59, 130, 246)),
    ("velours", "Jardin Velours", (22, 163, 74), (34, 197, 94)),
    ("orbite", "Orbite Cafe", (234, 88, 12), (249, 115, 22)),
    ("lumen", "Studio Lumen", (147, 51, 234), (168, 85, 247)),
    ("pixel", "Carnet Pixel", (220, 38, 38), (239, 68, 68)),
    ("brume", "Bibliotheque Brume", (13, 148, 136), (20, 184, 166)),
    ("sable", "Dunes de Sable", (202, 138, 4), (234, 179, 8)),
]


def png(rgb, size=32, ring=True):
    """Solid disc favicon (RGBA PNG) without any external library."""
    r0, g0, b0 = rgb
    rows = []
    c = (size - 1) / 2
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5
            if d <= size / 2 - 0.5:
                inner = ring and d <= size / 4
                row += bytes((255, 255, 255, 255) if inner else (r0, g0, b0, 255))
            else:
                row += b"\0\0\0\0"
        rows.append(bytes(row))
    raw = b"".join(rows)

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def page(title, rgb):
    r, g, b = rgb
    return f"""<!doctype html><html lang="fr"><head><meta charset="utf-8">
<title>{title}</title><link rel="icon" type="image/png" href="/favicon.png">
<style>
 html,body{{margin:0;font:16px system-ui,sans-serif;background:#f6f6f8;color:#222}}
 header{{background:rgb({r},{g},{b});color:#fff;padding:28px 40px;font-size:28px;font-weight:600}}
 main{{padding:24px 40px;line-height:1.6;max-width:760px}}
 .card{{background:#fff;border-radius:12px;padding:16px 20px;margin:14px 0;box-shadow:0 1px 3px #0002}}
</style></head><body>
<header>{title}</header>
<main>
 <p>Site fictif servi localement pour les tests de Firefox-Zia. Aucune donnee reelle.</p>
 <div class="card">Lorem ipsum dolor sit amet, consectetur adipiscing elit.</div>
 <div class="card">Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.</div>
 <p><a id="next" href="/page2">Page suivante</a></p>
</main></body></html>"""


class _Server(ThreadingHTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        pass  # aborted connections (tab closed mid-load) are expected


class SiteServer:
    """Starts one ThreadingHTTPServer per fictitious site."""

    def __init__(self, slow_seconds=3.0, base_port=0):
        self.base_port = base_port  # fixed ports make screenshots comparable between runs
        self.servers = []
        self.sites = []
        self.slow_seconds = slow_seconds
        self.hits = []
        self.print_hits = False  # __main__ --log-hits: one "HIT <port> <path>" line per request

    def start(self):
        for i, (sid, title, rgb, fav) in enumerate(SITES):
            handler = self._handler(sid, title, rgb, fav)
            srv = _Server(("127.0.0.1", self.base_port + i if self.base_port else 0), handler)
            threading.Thread(target=srv.serve_forever, daemon=True).start()
            self.servers.append(srv)
            self.sites.append(dict(id=sid, title=title, rgb=rgb, favicon_rgb=fav,
                                   url=f"http://127.0.0.1:{srv.server_port}/"))
        return self

    def _handler(self, sid, title, rgb, fav):
        outer = self

        class H(BaseHTTPRequestHandler):
            def do_GET(self):
                outer.hits.append((sid, self.path))
                if outer.print_hits:
                    print("HIT", self.server.server_port, self.path, flush=True)
                if self.path.startswith("/favicon"):
                    body, ctype = png(fav), "image/png"
                elif self.path.startswith("/slow"):
                    time.sleep(outer.slow_seconds)
                    body, ctype = page(title + " (lent)", rgb).encode(), "text/html; charset=utf-8"
                elif self.path.startswith("/page2"):
                    body, ctype = page(title + " - page 2", rgb).encode(), "text/html; charset=utf-8"
                else:
                    body, ctype = page(title, rgb).encode(), "text/html; charset=utf-8"
                self.send_response(200)
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(body)))
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, *_):
                pass

        return H

    def stop(self):
        for s in self.servers:
            s.shutdown()


if __name__ == "__main__":
    import sys
    srv = SiteServer()
    srv.print_hits = "--log-hits" in sys.argv
    srv.start()
    for s in srv.sites:
        print(s["url"], s["title"])
    sys.stdout.flush()
    try:
        while True:
            time.sleep(3600)
    except KeyboardInterrupt:
        srv.stop()
