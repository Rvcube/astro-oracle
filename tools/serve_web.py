#!/usr/bin/env python3
"""Static server for the Flutter web build with no-cache headers.

Prevents browsers (and their heuristics) from serving stale main.dart.js /
assets after a rebuild: every response gets Cache-Control: no-store.
"""
import http.server
import os
import sys

ROOT = os.path.join(os.path.dirname(__file__), '..', 'app', 'build', 'web')
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8321


class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cache-Control', 'no-store, max-age=0, must-revalidate')
        self.send_header('Pragma', 'no-cache')
        self.send_header('Expires', '0')
        super().end_headers()

    def guess_type(self, path):
        t = super().guess_type(path)
        if path.endswith(('.js', '.mjs')):
            return 'application/javascript'
        if path.endswith('.wasm'):
            return 'application/wasm'
        if path.endswith('.json'):
            return 'application/json'
        return t


if __name__ == '__main__':
    os.chdir(ROOT)
    http.server.ThreadingHTTPServer(('0.0.0.0', PORT), Handler).serve_forever()