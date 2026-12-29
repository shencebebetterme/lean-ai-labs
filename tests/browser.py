"""Optional offline UI checks with Playwright and a local Chromium binary."""

import os
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
PAGE = (ROOT / "index.html").as_uri()
# Each input should expose a specific branch of the teaching example.
TRIALS = {
    "MiniGPU": ("bit", 0, "Different addresses"),
    "MiniTensor": ("q0", 0, "Equal scores"),
    "MiniFloat": ("tick", 64, "saturates"),
    "MiniAttention": ("mask", 0, "undefined"),
    "MiniCompiler": ("x", 0, "direct shift agrees"),
    "MiniCollectives": ("n", 1, "expected sum"),
    "MiniAutodiff": ("x", 0, "At zero"),
    "MiniKVCache": ("spare", 2, "Rejected"),
}


def exercise(page, mobile):
    page.set_viewport_size({"width": 390 if mobile else 1280, "height": 840})
    page.goto(PAGE)
    for i, (name, (key, value, witness)) in enumerate(TRIALS.items()):
        if mobile:
            page.select_option("#mobile-picker", str(i))
        else:
            page.click(f"#lessons a[href='#{name}']")
        page.wait_for_function("n => document.title === n + ' · Lean Factory Academy'", arg=name)
        initial = page.inner_text("#figure")
        assert initial and "undefined" not in initial
        source = page.get_attribute("#proof", "href")
        assert source.startswith(name + "/") and (ROOT / source).is_file()
        control = f"#in-{key}"
        page.fill(control, str(value))
        assert witness in page.inner_text("#summary"), name
        if name == "MiniCollectives":
            assert page.input_value("#in-k") == "0"
            assert page.get_attribute("#in-k", "max") == "0"
        for target in ("zh-CN", "en"):
            page.click("#language")
            page.wait_for_selector(f'html[lang="{target}"]')
            assert page.input_value(control) == str(value)
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth"), name
            manual = page.get_attribute("#guide", "href")
            suffix = ".zh-CN" if target == "zh-CN" else ""
            assert manual == f"{name}/README{suffix}.md" and (ROOT / manual).is_file()
        page.click("#reset")
        assert page.inner_text("#figure") == initial
    page.click("#next")
    page.wait_for_function('() => document.title.startsWith("MiniGPU")')


def main():
    errors, network = [], []
    with sync_playwright() as runtime:
        browser = runtime.chromium.launch(executable_path=os.environ.get("CHROME_BIN"))
        page = browser.new_page(offline=True)
        page.set_default_timeout(5000)
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("request", lambda req: network.append(req.url) if not req.url.startswith("file:") else None)
        for mobile in (False, True):
            exercise(page, mobile)
        browser.close()
    assert not network, network
    assert not errors, errors
    print("Offline lab OK on desktop and mobile, both languages, 8 lessons.")


if __name__ == "__main__":
    main()
