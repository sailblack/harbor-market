#!/usr/bin/env python3
# web_login.py EMAIL STATE_FILE : sign in to the local test Harbor via magic link from the local mail sink.
import sys, os, glob, quopri, re, asyncio
from playwright.async_api import async_playwright
email, state = sys.argv[1:3]
B = "http://127.0.0.1:3032"
async def main():
    before = set(glob.glob("mails/*"))
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path="/usr/bin/google-chrome", headless=True)
        ctx = await b.new_context(viewport={"width": 1280, "height": 900})
        page = await ctx.new_page()
        await page.goto(B + "/login?return_to=%2Fmessages")
        await page.fill('input[name="email"]', email)
        await page.locator('form:has(input[name="email"]) button[type="submit"], form:has(input[name="email"]) button').first.click()
        await page.wait_for_timeout(2000)
        link = None
        for _ in range(10):
            for f in sorted(set(glob.glob("mails/*")) - before):
                txt = quopri.decodestring(open(f, "rb").read()).decode("utf8", "replace")
                if email in txt and "sign-in link" in txt:
                    m = re.search(r"http://127\.0\.0\.1:3032/oauth/magic\?token=[A-Za-z0-9_%.-]+", txt)
                    if m: link = m.group(0)
            if link: break
            await page.wait_for_timeout(1000)
        if not link:
            print("no magic link found"); return
        await page.goto(link)
        await page.wait_for_timeout(1500)
        print("after login url:", page.url)
        await ctx.storage_state(path=state)
        os.chmod(state, 0o600)
        await b.close()
asyncio.run(main())
