"""Run the local simulator music library: python3 scripts/serve_audio.py"""
import argparse
import hashlib
import json
import mimetypes
import re
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

FORMATS = {".aac", ".caf", ".flac", ".m4a", ".mp3", ".wav", ".aif", ".aiff", ".alac"}


def scan(root):
    catalog = []
    files = {}
    seen = set()
    for path in sorted(root.glob("*/*"), key=lambda p: (p.parent.name, p.stem, p.suffix.lower() != ".m4a", p.name)):
        if not path.is_file() or path.suffix.lower() not in FORMATS or path.stem == "soft-tides":
            continue
        if path.is_symlink() or path.parent.is_symlink() or path.name.startswith("."):
            continue
        recording = (path.parent.name, path.stem)
        if recording in seen:
            continue
        seen.add(recording)
        key = hashlib.sha256(path.relative_to(root).as_posix().encode()).hexdigest()
        route = f"/audio/{key}{path.suffix.lower()}"
        catalog.append(dict(category=path.parent.name, name=path.stem, route=route))
        files[route] = path
    return catalog, files


def byte_range(header, size):
    match = re.fullmatch(r"bytes=(\d*)-(\d*)", header)
    if not match or not any(match.groups()) or not size:
        raise ValueError
    first, last = match.groups()
    start = int(first) if first else max(0, size - int(last))
    end = min(size - 1, int(last)) if first and last else size - 1
    if start > end:
        raise ValueError
    return start, end


class AudioHandler(BaseHTTPRequestHandler):
    def do_HEAD(self):
        self.serve(body=False)

    def do_GET(self):
        self.serve(body=True)

    def serve(self, body):
        route = urlsplit(self.path).path
        if route == "/catalog":
            rows, self.server.files = scan(self.server.root)
            payload = json.dumps(rows, ensure_ascii=False).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            if body:
                self.wfile.write(payload)
            return
        path = self.server.files.get(route)
        if path is None or not path.is_file():
            self.send_error(HTTPStatus.NOT_FOUND)
            return
        size = path.stat().st_size
        header = self.headers.get("Range")
        try:
            start, end = byte_range(header, size) if header else (0, size - 1)
        except ValueError:
            self.send_response(416)
            self.send_header("Content-Range", f"bytes */{size}")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        self.send_response(206 if header else 200)
        self.send_header("Content-Type", mimetypes.guess_type(path.name)[0] or "application/octet-stream")
        self.send_header("Accept-Ranges", "bytes")
        if header:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        remaining = end - start + 1
        self.send_header("Content-Length", str(remaining))
        self.end_headers()
        if body:
            try:
                with path.open("rb") as stream:
                    stream.seek(start)
                    while remaining:
                        chunk = stream.read(min(65536, remaining))
                        if not chunk:
                            break
                        self.wfile.write(chunk)
                        remaining -= len(chunk)
            except (BrokenPipeError, ConnectionResetError):
                pass  # AVPlayer closes ranges when the listener seeks or switches tracks.


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--library", type=Path, default=Path(__file__).resolve().parents[1] / "轻松频率/Audio")
    args = parser.parse_args()
    if not args.library.is_dir():
        parser.error("Audio library directory does not exist")
    with ThreadingHTTPServer(("127.0.0.1", 18765), AudioHandler) as server:
        server.root = args.library.resolve()
        _, server.files = scan(server.root)
        print(f"EasyFreq: {len(server.files)} tracks at http://127.0.0.1:18765/catalog", flush=True)
        server.serve_forever()
