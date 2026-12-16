#!/usr/bin/env python3
# web_reply.py STATE THREAD_ID TEXT OUT.png : type a human reply in the web thread and send it.
import sys, asyncio
from playwright.async_api import async_playwright
state, tid, text, out = sys.argv[1:5]
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path="/usr/bin/google-chrome", headless=True)
        ctx = await b.new_context(storage_state=state, viewport={"width": 1280, "height": 900})
        page = await ctx.new_page()
        await page.goto(f"http://127.0.0.1:3032/messages/{tid}")
        await page.fill('form.msg-reply textarea[name="body"]', text)
        await page.locator('form.msg-reply button[type="submit"], form.msg-reply button').first.click()
        await page.wait_for_load_state("domcontentloaded")
        await page.wait_for_timeout(1500)
        print("url:", page.url)
        print((await page.evaluate("document.body.innerText"))[-900:])
        await page.screenshot(path=out, full_page=True)
        await b.close()
asyncio.run(main())
