#!/usr/bin/env python3
# web_shot.py STATE PATH OUT.png [WIDTHxHEIGHT]
import sys, asyncio
from playwright.async_api import async_playwright
state, path, out = sys.argv[1:4]
w, h = (sys.argv[4] if len(sys.argv) > 4 else "1280x900").split("x")
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path="/usr/bin/google-chrome", headless=True)
        ctx = await b.new_context(storage_state=state, viewport={"width": int(w), "height": int(h)})
        page = await ctx.new_page()
        await page.goto("http://127.0.0.1:3032" + path)
        await page.wait_for_timeout(1500)
        print("url:", page.url)
        txt = await page.evaluate("document.body.innerText")
        print(txt[:2500])
        await page.screenshot(path=out, full_page=True)
        await b.close()
asyncio.run(main())
