#!/usr/bin/env python3
"""SVG to PNG without transparency. Needs playwright with a Chromium (`CHROME` may name one) and Pillow."""
import os
import pathlib

from PIL import Image
from playwright.sync_api import sync_playwright

HERE = pathlib.Path(__file__).parent
OUT = HERE.parent.parent / "App/Resources/Assets.xcassets/AppIcon.appiconset"

with sync_playwright() as p:
    browser = p.chromium.launch(executable_path=os.environ.get("CHROME"), args=["--no-sandbox"])
    page = browser.new_page(viewport={"width": 1024, "height": 1024})
    for svg in sorted(HERE.glob("*.svg")):
        page.set_content(f"<style>*{{margin:0}}svg{{display:block}}</style>{svg.read_text()}")
        target = OUT / f"{svg.stem}.png"
        page.screenshot(path=target)
        Image.open(target).convert("RGB").save(target, optimize=True)
    browser.close()
