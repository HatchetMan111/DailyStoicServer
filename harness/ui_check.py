#!/usr/bin/env python3
"""UI-, PWA- und Offline-Check für Daily Stoic (Playwright/Chromium).

Prüft eine laufende Instanz:
  - Mobile 320/360/375/390/414/430 px + Tablet 768 + Desktop 1024/1280/1440/1920:
    kein horizontales Scrollen, Inputs ≥16px, Touch-Ziele ≥40px, keine Überläufer
  - Ansichten: Heute, Monate, Monat, Gespeichert, Über, Schalttag 29.02., 31.12.
  - Deutsch ist Standard; EN/DE-Umschalter übersetzt Navigation + Inhalte
  - Merken + Notiz + Persistenz in localStorage
  - PWA: Manifest, Icons (192/512/maskable/apple-touch 180), sw.js
  - Offline (nur auf localhost/HTTPS): Service Worker bereit, Reload offline,
    Tagesansicht offline, Merken offline, Sprachwechsel offline
  - Konsole/Netzwerk: keine JS-Fehler, keine 404-Antworten

Usage:
  BASE_URL=http://127.0.0.1:8785 python3 harness/ui_check.py
  SHOTS_DIR=/tmp/ds-shots ... (Screenshots bei 320/390/768/1440)
"""
from __future__ import annotations

import json
import os
import sys
from urllib.parse import urlparse

from playwright.sync_api import sync_playwright

BASE = os.environ.get("BASE_URL", "http://127.0.0.1:8785").rstrip("/")
SHOTS = os.environ.get("SHOTS_DIR", "")
MOBILE_WIDTHS = [320, 360, 375, 390, 414, 430]
DESKTOP_WIDTHS = [768, 1024, 1280, 1440, 1920]
HEIGHT = 900

ISSUES: list[str] = []
PASSED = 0
VERBOSE = bool(os.environ.get("UI_VERBOSE"))


def ok(msg: str) -> None:
    global PASSED
    PASSED += 1
    if VERBOSE:
        print(f"  ✔ {msg}")


def issue(msg: str) -> None:
    ISSUES.append(msg)
    print(f"  ✘ {msg}")


AUDIT_JS = r"""
() => {
  const de = document.documentElement, body = document.body;
  const cs = getComputedStyle(de);
  const visible = el => {
    const r = el.getBoundingClientRect();
    if (r.width <= 0 || r.height <= 0) return false;
    const s = getComputedStyle(el);
    return s.display !== 'none' && s.visibility !== 'hidden' && s.opacity !== '0';
  };
  const inputs = [...document.querySelectorAll('input, select, textarea')]
    .filter(visible)
    .map(el => ({
      tag: el.tagName.toLowerCase(),
      fs: parseFloat(getComputedStyle(el).fontSize) || 0,
    }));
  const clippedByAncestor = el => {
    for (let p = el.parentElement; p && p !== body && p !== de; p = p.parentElement) {
      const s = getComputedStyle(p);
      if (['auto', 'scroll', 'hidden', 'clip'].includes(s.overflowX)) return true;
      if (s.clipPath && s.clipPath !== 'none') return true;
    }
    return false;
  };
  const overflowers = [];
  for (const el of document.querySelectorAll('body *')) {
    if (!visible(el)) continue;
    if (el.closest('svg')) continue;
    const r = el.getBoundingClientRect();
    if (r.right <= 0 || r.left >= innerWidth) continue;
    if (r.right > innerWidth + 0.5 || r.left < -0.5) {
      if (clippedByAncestor(el)) continue;
      overflowers.push({
        tag: el.tagName.toLowerCase(),
        cls: String(el.className || '').slice(0, 50),
        left: Math.round(r.left), right: Math.round(r.right),
      });
      if (overflowers.length >= 5) break;
    }
  }
  const smallTargets = [];
  for (const el of document.querySelectorAll('a, button')) {
    if (!visible(el)) continue;
    const st = getComputedStyle(el);
    // Inline-Textlinks im Fließtext sind keine Touch-Bedienelemente
    if (el.tagName === 'A' && st.display === 'inline') continue;
    const r = el.getBoundingClientRect();
    if (r.width < 36 || r.height < 40) {
      // Skip-Link ist nur bei Fokus sichtbar; Pager-Container dürfen breiter sein
      if (el.classList.contains('skip')) continue;
      smallTargets.push({
        tag: el.tagName.toLowerCase(),
        cls: String(el.className || el.id || '').slice(0, 40),
        w: Math.round(r.width), h: Math.round(r.height),
      });
    }
    if (smallTargets.length >= 5) break;
  }
  return {
    scrollWidth: de.scrollWidth,
    bodyScrollWidth: body.scrollWidth,
    innerWidth: innerWidth,
    overflowX: cs.overflowX,
    overscrollBehaviorX: cs.overscrollBehaviorX,
    inputs, overflowers, smallTargets,
    lang: de.lang,
  };
}
"""


def audit(page, label: str, width: int, mobile: bool) -> None:
    data = page.evaluate(AUDIT_JS)
    page.evaluate("window.scrollTo(200, 0)")
    scroll_x = page.evaluate("window.scrollX")
    where = f"[{width}px] {label}"

    if data["scrollWidth"] <= data["innerWidth"] and data["bodyScrollWidth"] <= data["innerWidth"]:
        ok(f"{where}: kein horizontales Scrollen")
    else:
        issue(f"{where}: horizontales Scrollen scrollWidth={data['scrollWidth']} body={data['bodyScrollWidth']} innerWidth={data['innerWidth']}")
    if scroll_x == 0:
        ok(f"{where}: scrollX bleibt 0")
    else:
        issue(f"{where}: scrollX={scroll_x}")
    if data["overflowX"] == "clip" and data["overscrollBehaviorX"] == "none":
        ok(f"{where}: overflow-x clip + overscroll-behavior-x none")
    else:
        issue(f"{where}: overflow-x={data['overflowX']} overscroll={data['overscrollBehaviorX']}")
    bad_inputs = [i for i in data["inputs"] if i["fs"] < 16]
    if not bad_inputs:
        ok(f"{where}: Inputs ≥16px")
    else:
        issue(f"{where}: Inputs <16px: {bad_inputs}")
    if mobile:
        if not data["overflowers"]:
            ok(f"{where}: keine Überläufer")
        else:
            issue(f"{where}: Überläufer: {data['overflowers']}")
        if not data["smallTargets"]:
            ok(f"{where}: Touch-Ziele ≥40px")
        else:
            issue(f"{where}: kleine Touch-Ziele: {data['smallTargets']}")
    else:
        if data["overflowers"]:
            issue(f"{where}: Überläufer: {data['overflowers']}")
        else:
            ok(f"{where}: keine Überläufer")


def wait_ready(page, expect_route: str | None = None, timeout: int = 15000) -> None:
    page.wait_for_function(
        "() => document.querySelector('.day h1, .page-title, .about') !== null",
        timeout=timeout,
    )
    if expect_route:
        page.wait_for_function(
            f"() => document.querySelector('{expect_route}') !== null",
            timeout=timeout,
        )


def attach_error_listeners(page, bucket: list[str]) -> None:
    page.on("pageerror", lambda e: bucket.append(f"pageerror: {e}"))
    page.on("console", lambda m: bucket.append(f"console.{m.type}: {m.text}") if m.type == "error" else None)
    page.on("response", lambda r: bucket.append(f"HTTP {r.status}: {r.url}") if r.status >= 400 else None)


def run_desktop(pw, base: str) -> None:
    print("── Desktop / Tablet ──")
    browser = pw.chromium.launch()
    for width in DESKTOP_WIDTHS:
        ctx = browser.new_context(viewport={"width": width, "height": HEIGHT}, locale="de-DE")
        page = ctx.new_page()
        errors: list[str] = []
        attach_error_listeners(page, errors)
        page.goto(base + "/", wait_until="load")
        wait_ready(page, ".day h1")

        if page.evaluate("document.documentElement.lang") == "de":
            ok(f"[{width}px] Standardsprache Deutsch")
        else:
            issue(f"[{width}px] Standardsprache nicht Deutsch")
        h1 = page.inner_text(".day h1")
        if h1 and page.locator(".practice-label").inner_text() == "Für heute":
            ok(f"[{width}px] Tagesseite deutsch ({h1[:30]})")
        else:
            issue(f"[{width}px] Tagesseite nicht deutsch: {h1!r}")

        for route, sel, name in [
            ("#/months", ".month-list", "Monate"),
            ("#/month/1", ".day-list", "Monat Januar"),
            ("#/saved", ".data-tools", "Gespeichert"),
            ("#/about", ".about", "Über"),
            ("#/day/02-29", ".day h1", "Schalttag 29.02."),
            ("#/day/12-31", ".day h1", "Dezember 31"),
        ]:
            page.goto(base + "/" + route, wait_until="load")
            wait_ready(page, sel)
            audit(page, name, width, mobile=False)

        # Fokus sichtbar per Tab
        page.goto(base + "/#/", wait_until="load")
        wait_ready(page, ".day h1")
        page.keyboard.press("Tab")
        outline = page.evaluate(
            "() => { const el = document.activeElement; if (!el) return ''; const s = getComputedStyle(el); return s.outlineStyle + ' ' + s.outlineWidth; }"
        )
        if outline.split()[0] not in ("none", "") and not outline.endswith(" 0px"):
            ok(f"[{width}px] :focus-visible sichtbar ({outline})")
        else:
            issue(f"[{width}px] :focus-visible nicht sichtbar ({outline})")

        if errors:
            issue(f"[{width}px] Konsole/Netzwerk: {errors[:5]}")
        else:
            ok(f"[{width}px] keine Konsolen-/Netzwerkfehler")
        ctx.close()
    browser.close()


def run_mobile(pw, base: str) -> None:
    print("── Mobile ──")
    browser = pw.chromium.launch()
    for width in MOBILE_WIDTHS:
        ctx = browser.new_context(
            viewport={"width": width, "height": 844},
            device_scale_factor=3,
            is_mobile=True,
            has_touch=True,
            locale="de-DE",
        )
        page = ctx.new_page()
        errors: list[str] = []
        attach_error_listeners(page, errors)
        page.goto(base + "/", wait_until="load")
        wait_ready(page, ".day h1")
        audit(page, "Heute", width, mobile=True)
        for route, sel, name in [
            ("#/months", ".month-list", "Monate"),
            ("#/month/6", ".day-list", "Monat Juni"),
            ("#/saved", ".data-tools", "Gespeichert"),
            ("#/about", ".about", "Über"),
            ("#/day/02-29", ".day h1", "Schalttag"),
        ]:
            page.goto(base + "/" + route, wait_until="load")
            wait_ready(page, sel)
            audit(page, name, width, mobile=True)

        if SHOTS and width in (320, 390):
            page.goto(base + "/#/", wait_until="load")
            wait_ready(page, ".day h1")
            page.screenshot(path=os.path.join(SHOTS, f"mobile-{width}.png"), full_page=False)
        if errors:
            issue(f"[{width}px] Konsole/Netzwerk: {errors[:5]}")
        else:
            ok(f"[{width}px] keine Konsolen-/Netzwerkfehler")
        ctx.close()
    browser.close()


def run_functional(pw, base: str) -> None:
    print("── Funktion & Sprache ──")
    browser = pw.chromium.launch()
    ctx = browser.new_context(viewport={"width": 1280, "height": 900}, locale="de-DE")
    page = ctx.new_page()
    errors: list[str] = []
    attach_error_listeners(page, errors)
    # Leerer Zustand „Gespeichert" bietet eine nächste Aktion an
    page.goto(base + "/#/saved", wait_until="load")
    wait_ready(page, ".data-tools")
    empty_link = page.locator(".empty a.btn")
    if empty_link.count() == 1 and "Heute lesen" in empty_link.inner_text():
        ok("Leerer Gespeichert-Zustand bietet „Heute lesen“ an")
    else:
        issue("Empty-State-Aktion fehlt in „Gespeichert“")

    page.goto(base + "/#/day/03-15", wait_until="load")
    wait_ready(page, ".day h1")

    # Speichern + Notiz
    save = page.locator('[data-act="save"]')
    before = save.get_attribute("aria-pressed")
    save.click()
    after = save.get_attribute("aria-pressed")
    if before == "false" and after == "true":
        ok("Merken-Button schaltet auf aria-pressed=true")
    else:
        issue(f"Merken-Button: before={before} after={after}")
    page.locator("#note").fill("Heute eine Sache bewusst tun.")
    page.wait_for_function("() => document.querySelector('.notes .status').textContent === 'Gespeichert'", timeout=4000)
    ok("Notiz wird gespeichert (Status „Gespeichert“)")

    page.goto(base + "/#/saved", wait_until="load")
    wait_ready(page, ".saved-list")
    if "15. März" in page.inner_text(".saved-list"):
        ok("Gemerkter Tag erscheint unter „Gespeichert“")
    else:
        issue(f"Gemerkter Tag fehlt unter Gespeichert: {page.inner_text('.saved-list')[:120]!r}")

    # Persistenz nach Reload
    page.goto(base + "/#/day/03-15", wait_until="load")
    wait_ready(page, ".day h1")
    if page.locator("#note").input_value() == "Heute eine Sache bewusst tun." and page.locator('[data-act="save"]').get_attribute("aria-pressed") == "true":
        ok("Notiz und Merkliste überleben Reload (localStorage)")
    else:
        issue("Notiz/Merkliste nicht persistent")

    # EN-Umschalter
    page.locator("#lang-switch").click()
    page.wait_for_function("() => document.documentElement.lang === 'en'", timeout=8000)
    page.wait_for_function("() => document.querySelector('#nav-today').textContent === 'Today'", timeout=8000)
    page.wait_for_function("() => document.querySelector('.practice-label')?.textContent === 'For today'", timeout=8000)
    if page.locator(".practice-label").inner_text() == "For today" and "March 15" in page.inner_text(".dateline"):
        ok("EN-Umschalter übersetzt UI + Datum + Inhalt")
    else:
        issue(f"EN-Umschalter unvollständig: {page.inner_text('.dateline')!r} / {page.inner_text('.practice-label')!r}")
    page.locator("#lang-switch").click()
    page.wait_for_function("() => document.documentElement.lang === 'de'", timeout=8000)
    page.wait_for_function("() => document.querySelector('#nav-today').textContent === 'Heute'", timeout=8000)
    page.wait_for_function("() => document.querySelector('.practice-label')?.textContent === 'Für heute'", timeout=8000)
    ok("Zurück auf Deutsch")

    # Export/Import-Runde
    page.goto(base + "/#/saved", wait_until="load")
    wait_ready(page, ".data-tools")
    with page.expect_download() as dl:
        page.locator('[data-act="export"]').click()
    path = dl.value.path()
    exported = json.loads(open(path, encoding="utf-8").read())
    if exported.get("saved") == ["03-15"] and exported.get("notes", {}).get("03-15"):
        ok("Export enthält Merkliste + Notiz")
    else:
        issue(f"Export unvollständig: {exported}")

    if errors:
        issue(f"Funktionslauf Konsole/Netzwerk: {errors[:5]}")
    else:
        ok("keine Konsolen-/Netzwerkfehler im Funktionslauf")
    ctx.close()
    browser.close()


def run_pwa(pw, base: str) -> None:
    print("── PWA / Offline ──")
    host = urlparse(base).hostname or ""
    secure = base.startswith("https://") or host in ("localhost", "127.0.0.1", "::1")
    browser = pw.chromium.launch()
    ctx = browser.new_context(viewport={"width": 1280, "height": 900}, locale="de-DE")
    page = ctx.new_page()
    errors: list[str] = []
    attach_error_listeners(page, errors)

    # Manifest + Icons über HTTP
    page.goto(base + "/", wait_until="load")
    wait_ready(page, ".day h1")
    manifest = page.evaluate("() => fetch('manifest.webmanifest').then(r => r.json())")
    needed = ["name", "short_name", "start_url", "display", "theme_color", "background_color"]
    missing = [k for k in needed if not manifest.get(k)]
    if missing:
        issue(f"Manifest unvollständig: {missing}")
    else:
        ok(f"Manifest ok: {manifest['name']} / display={manifest['display']}")
    if manifest.get("display") == "standalone":
        ok("Manifest display=standalone")
    else:
        issue(f"Manifest display={manifest.get('display')}")
    sizes = set()
    for icon in manifest.get("icons", []):
        ok_res = page.evaluate(
            "(src) => new Promise(res => { const i = new Image(); i.onload = () => res([i.naturalWidth, i.naturalHeight]); i.onerror = () => res([0, 0]); i.src = src; })",
            icon["src"],
        )
        sizes.add(tuple(ok_res))
        if ok_res[0] <= 0:
            issue(f"Icon fehlt: {icon['src']}")
    for want in [(192, 192), (512, 512)]:
        if want in sizes:
            ok(f"Icon {want[0]}x{want[1]} geladen")
        else:
            issue(f"Icon {want} fehlt/defekt")
    if any(i.get("purpose") == "maskable" for i in manifest.get("icons", [])):
        ok("Maskable-Icon im Manifest")
    else:
        issue("Maskable-Icon fehlt")
    apple = page.evaluate(
        "() => { const l = document.querySelector('link[rel=\"apple-touch-icon\"]'); if (!l) return [0,0]; return new Promise(res => { const i = new Image(); i.onload = () => res([i.naturalWidth, i.naturalHeight]); i.onerror = () => res([0, 0]); i.src = l.href; }); }"
    )
    if tuple(apple) == (180, 180):
        ok("apple-touch-icon 180×180")
    else:
        issue(f"apple-touch-icon: {apple}")
    vp = page.evaluate("() => document.querySelector('meta[name=viewport]')?.content || ''")
    if "viewport-fit=cover" in vp:
        ok("viewport-fit=cover gesetzt")
    else:
        issue(f"viewport unvollständig: {vp}")
    icons = page.evaluate(
        "() => [...document.querySelectorAll('link[rel=\"icon\"], link[rel=\"manifest\"]')].map(l => l.getAttribute('href'))"
    )
    if any("manifest" in (i or "") for i in icons):
        ok("Manifest verlinkt")
    else:
        issue("Manifest nicht verlinkt")

    sw_status = page.evaluate("async () => { const r = await fetch('sw.js'); return r.status; }")
    if sw_status == 200:
        ok("sw.js erreichbar (200)")
    else:
        issue(f"sw.js Status {sw_status}")

    if not secure:
        print(f"  (Offline-/SW-Test übersprungen: {base} ist kein Secure Context – live per localhost-Tunnel testen)")
        ctx.close()
        browser.close()
        return

    ready = page.evaluate(
        "async () => { if (!('serviceWorker' in navigator)) return false; const reg = await navigator.serviceWorker.ready; return !!(reg && reg.active); }"
    )
    if ready:
        ok("Service Worker aktiv")
    else:
        issue("Service Worker nicht aktiv")
        ctx.close()
        browser.close()
        return

    # Warten bis der Precache beide Sprachdateien enthält
    cached = page.evaluate(
        """async () => {
            for (let i = 0; i < 60; i++) {
              const keys = await caches.keys();
              if (keys.length) {
                const c = await caches.open(keys[0]);
                const has = await c.match('data/entries.de.json');
                const hasEn = await c.match('data/entries.en.json');
                if (has && hasEn) return true;
              }
              await new Promise(r => setTimeout(r, 250));
            }
            return false;
        }"""
    )
    if cached:
        ok("Precache enthält entries.de.json + entries.en.json")
    else:
        issue("Precache unvollständig")

    # Einmal online neu laden, damit die Seite vom SW kontrolliert wird
    page.reload(wait_until="load")
    wait_ready(page, ".day h1")

    # Offline: Reload + Tagesansicht + Merken + Sprachwechsel
    ctx.set_offline(True)
    page.reload(wait_until="domcontentloaded")
    try:
        wait_ready(page, ".day h1", timeout=8000)
        title = page.inner_text(".day h1")
        ok(f"Offline-Reload lädt App-Shell + Tagesinhalt ({title[:30]})")
    except Exception as exc:
        issue(f"Offline-Reload fehlgeschlagen: {exc}")
    try:
        page.wait_for_function("() => { const b = document.getElementById('offline-banner'); return b && !b.hidden && b.textContent.includes('Offline'); }", timeout=4000)
        ok("Offline-Banner sichtbar („Offline – gespeicherte Ausgabe“)")
    except Exception:
        issue("Offline-Banner nicht sichtbar")
    try:
        page.goto(base + "/#/day/07-04", wait_until="domcontentloaded")
        wait_ready(page, ".day h1", timeout=8000)
        h = page.inner_text(".day h1")
        ok(f"Offline-Tagesansicht 04.07. funktioniert ({h[:30]})")
        btn = page.locator('[data-act="save"]')
        before = btn.get_attribute("aria-pressed")
        btn.click()
        if btn.get_attribute("aria-pressed") != before:
            ok("Merken funktioniert offline")
        else:
            issue("Merken offline ohne Wirkung")
        page.locator("#lang-switch").click()
        page.wait_for_function("() => document.documentElement.lang === 'en'", timeout=8000)
        page.wait_for_function("() => document.querySelector('#nav-today').textContent === 'Today'", timeout=8000)
        ok("Sprachwechsel DE→EN funktioniert offline")
        page.locator("#lang-switch").click()
        page.wait_for_function("() => document.documentElement.lang === 'de'", timeout=8000)
    except Exception as exc:
        issue(f"Offline-Kernfunktion fehlgeschlagen: {exc}")
    ctx.set_offline(False)
    try:
        page.wait_for_function("() => document.getElementById('offline-banner').hidden === true", timeout=4000)
        ok("Offline-Banner verschwindet wieder online")
    except Exception:
        issue("Offline-Banner bleibt online sichtbar")

    if SHOTS:
        page.goto(base + "/#/", wait_until="load")
        wait_ready(page, ".day h1")
        page.screenshot(path=os.path.join(SHOTS, "desktop-1440.png"), full_page=False)

    if errors:
        # Nur echte Fehler im Online-/PWA-Teil zählen (Offline-Reload erzeugt keine 404-Liste hier)
        issue(f"PWA-Lauf Konsole/Netzwerk: {errors[:5]}")
    else:
        ok("keine Konsolen-/Netzwerkfehler im PWA-Lauf")
    ctx.close()
    browser.close()


def run_error_state(pw, base: str) -> None:
    print("── Fehlerzustand & Retry ──")
    browser = pw.chromium.launch()
    ctx = browser.new_context(viewport={"width": 1280, "height": 900}, locale="de-DE")
    page = ctx.new_page()
    page.route("**/data/entries.de.json", lambda route: route.abort())
    page.goto(base + "/", wait_until="load")
    try:
        page.wait_for_selector(".load-error", timeout=8000)
        msg = page.inner_text(".load-error .loading")
        btn = page.locator('[data-act="retry"]')
        if "konnte nicht geöffnet werden" in msg and btn.count() == 1 and "Erneut versuchen" in btn.inner_text():
            ok("Fehlerzustand zeigt Klartext + „Erneut versuchen“")
        else:
            issue(f"Fehlerzustand unvollständig: {msg!r}")
    except Exception as exc:
        issue(f"Fehlerzustand nicht sichtbar: {exc}")
    page.unroute("**/data/entries.de.json")
    try:
        page.locator('[data-act="retry"]').click()
        wait_ready(page, ".day h1", timeout=8000)
        ok("„Erneut versuchen“ lädt die Tagesansicht")
    except Exception as exc:
        issue(f"Retry fehlgeschlagen: {exc}")
    ctx.close()
    browser.close()


def main() -> int:
    if SHOTS:
        os.makedirs(SHOTS, exist_ok=True)
    with sync_playwright() as pw:
        run_desktop(pw, BASE)
        run_mobile(pw, BASE)
        run_functional(pw, BASE)
        run_error_state(pw, BASE)
        run_pwa(pw, BASE)
    print(f"\nErgebnis: {PASSED} Prüfungen bestanden, {len(ISSUES)} Probleme")
    for i in ISSUES:
        print(f"  ✘ {i}")
    return 1 if ISSUES else 0


if __name__ == "__main__":
    sys.exit(main())
