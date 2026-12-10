"""Serve Blacktide's local UI previews."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

from lupa.lua51 import LuaRuntime


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
ASSETS = {
    "/": (HERE / "chat_status_preview.html", "text/html; charset=utf-8"),
    "/alerts": (HERE / "alert_preview.html", "text/html; charset=utf-8"),
    "/settings": (HERE / "settings_preview.html", "text/html; charset=utf-8"),
    "/settings.js": (HERE / "settings_preview.js", "text/javascript; charset=utf-8"),
    "/selection-edge.svg": (ROOT / "Art/minimal-icons/selection-edge.svg", "image/svg+xml"),
    "/alert-art/icon": (ROOT / "Media/BlacktideIcon.tga", "application/octet-stream"),
    "/alert-art/swirl": (ROOT / "Media/swirl.tga", "application/octet-stream"),
    "/alert-art/kraken": (ROOT / "Art/pins/kraken.png", "image/png"),
    "/alert-art/bounty-scroll": (ROOT / "Art/bountyOpenScroll.png", "image/png"),
    "/font": (ROOT / "Media/fonts/EBGaramond-Regular.ttf", "font/ttf"),
}


def render(width, language, scenario):
    lua = LuaRuntime()
    source = (HERE / "chat_status_preview.lua").read_text(encoding="utf-8")
    height, nodes = lua.execute(source, width, language, scenario)
    result = []
    for index in range(1, len(nodes) + 1):
        node = nodes[index]
        item = dict(node)
        if "color" in item:
            item["color"] = [item["color"][channel] for channel in (1, 2, 3)]
        result.append(item)
    return {"height": height, "nodes": result}


def settings(language):
    lua = LuaRuntime()
    source = (HERE / "settings_preview.lua").read_text(encoding="utf-8")
    sections, labels = lua.execute(source, language)
    result = []
    for section in sections.values():
        rows = []
        for option in section["options"].values():
            row = dict(option)
            if "choices" in row:
                row["choices"] = list(row["choices"].values())
            rows.append(row)
        result.append({"id": section["id"], "label": section["label"], "options": rows})
    return {"sections": result, "labels": dict(labels)}


class Preview(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlsplit(self.path)
        if url.path in ASSETS:
            path, mime = ASSETS[url.path]
            self.send(200, mime, path.read_bytes())
        elif url.path in ("/status", "/settings-data"):
            params = parse_qs(url.query)
            try:
                language = params.get("lang", ["en"])[0]
                if url.path == "/settings-data":
                    data = settings(language)
                else:
                    width = max(320, min(1200, int(params.get("width", ["980"])[0])))
                    data = render(width, language, params.get("scenario", ["online"])[0])
                self.send(200, "application/json", json.dumps(data).encode())
            except Exception as exc:
                self.send(400, "text/plain; charset=utf-8", str(exc).encode())
        else:
            self.send_error(404)

    def send(self, status, mime, body):
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    os.chdir(ROOT)
    with ThreadingHTTPServer(("127.0.0.1", 8765), Preview) as server:
        print("http://127.0.0.1:8765", flush=True)
        server.serve_forever()
