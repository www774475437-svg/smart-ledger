#!/usr/bin/env python3
"""Takes the pictures shown on the welcome pages: the website (from the gh-pages branch, in
site/smart-ledger) is opened on each screen with a made-up book, in every language of the app.
The pictures are written to assets/shots/<language>/<screen>.webp."""
import functools, http.server, io, os, threading, time

from PIL import Image
from playwright.sync_api import sync_playwright

LANGS = ['ar', 'en', 'ur', 'hi', 'bn', 'zh', 'tr', 'fr', 'id']
SHOTS = ['accounts', 'quick', 'entry', 'statement', 'reminders', 'reports', 'rates', 'settings']
PORT = 8765


def serve():
    h = functools.partial(http.server.SimpleHTTPRequestHandler, directory='site')
    http.server.ThreadingHTTPServer.allow_reuse_address = True
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', PORT), h)
    threading.Thread(target=srv.serve_forever, daemon=True).start()


def main():
    serve()
    with sync_playwright() as p:
        b = p.chromium.launch()
        for lang in LANGS:
            os.makedirs(f'assets/shots/{lang}', exist_ok=True)
            for shot in SHOTS:
                # the line written as one speaks is understood in Arabic and English; the others show the English picture
                if shot == 'quick' and lang not in ('ar', 'en'):
                    continue
                ctx = b.new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=2, locale=lang)
                page = ctx.new_page()
                page.goto(f'http://127.0.0.1:{PORT}/smart-ledger/?shot={shot}&lang={lang}', wait_until='networkidle')
                page.wait_for_selector('flutter-view, flt-glass-pane', state='attached', timeout=60000)
                time.sleep(7)  # the app opens, the screen slides in, fallback fonts arrive
                png = page.screenshot()
                img = Image.open(io.BytesIO(png)).convert('RGB')
                img.save(f'assets/shots/{lang}/{shot}.webp', 'WEBP', quality=80, method=6)
                print(lang, shot, os.path.getsize(f'assets/shots/{lang}/{shot}.webp') // 1024, 'KB', flush=True)
                ctx.close()
        b.close()


if __name__ == '__main__':
    main()
