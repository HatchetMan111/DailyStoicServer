#!/usr/bin/env python3
"""Build site/data/entries.de.json + entries.en.json und stemple sw.js.

Quelle:
  content/de/MM.json  deutsche Übersetzung (Titel, Zitat, Citation, Reflexion, Praxis)
  content/en/MM.json  englische Originalinhalte (Upstream)

Prüft: 12 Monate, 366 Tage, identische IDs in gleicher Reihenfolge, alle
Felder nicht leer, Zitat/Titel/Reflexion/Praxis plausibel lang.
Gibt bei Fehlern Exit 1 aus.
"""
from __future__ import annotations

import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EN_DIR = ROOT / "content" / "en"
DE_DIR = ROOT / "content" / "de"
SITE = ROOT / "site"
DATA = SITE / "data"

DAYS_IN = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
FIELDS = ["title", "quote", "cite", "reflection", "practice"]
APP_FILES = ["index.html", "styles.css", "i18n.js", "app.js", "manifest.webmanifest"]

MONTHS_DE = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli",
             "August", "September", "Oktober", "November", "Dezember"]
MONTHS_EN = ["January", "February", "March", "April", "May", "June", "July",
             "August", "September", "October", "November", "December"]


def words(s: str) -> int:
    return len(re.findall(r"[0-9A-Za-zÀ-ɏÄÖÜäöüßẞ'’\-]+", s or ""))


def load_month(directory: Path, m: int) -> dict:
    path = directory / f"{m:02d}.json"
    if not path.exists():
        raise SystemExit(f"FEHLER: {path} fehlt")
    with path.open(encoding="utf-8") as f:
        return json.load(f)


def validate(month_en: dict, month_de: dict, m: int, errors: list[str]) -> None:
    tag = f"{m:02d}"
    if month_de.get("month") != m:
        errors.append(f"{tag}: month={month_de.get('month')!r} statt {m}")
    if not str(month_de.get("theme", "")).strip():
        errors.append(f"{tag}: theme fehlt")
    if not str(month_de.get("intro", "")).strip():
        errors.append(f"{tag}: intro fehlt")
    if month_de.get("name") != MONTHS_DE[m - 1]:
        errors.append(f"{tag}: name={month_de.get('name')!r}, erwartet {MONTHS_DE[m - 1]!r}")

    en_entries = month_en.get("entries") or []
    de_entries = month_de.get("entries") or []
    if len(de_entries) != len(en_entries):
        errors.append(f"{tag}: {len(de_entries)} Einträge statt {len(en_entries)}")
    if len(de_entries) != DAYS_IN[m - 1]:
        errors.append(f"{tag}: {len(de_entries)} Einträge statt {DAYS_IN[m - 1]} Tagen")

    for i, (en, de) in enumerate(zip(en_entries, de_entries)):
        where = f"{tag}-{en.get('id', i)}"
        for key in ("id", "month", "day", "src", "uid"):
            if de.get(key) != en.get(key):
                errors.append(f"{where}: {key}={de.get(key)!r} statt {en.get(key)!r}")
        for key in FIELDS:
            val = de.get(key)
            if not isinstance(val, str) or not val.strip():
                errors.append(f"{where}: {key} fehlt/leer")
                continue
            if val.strip() == str(en.get(key, "")).strip():
                errors.append(f"{where}: {key} ist unverändert englisch")
        if isinstance(de.get("title"), str) and de["title"].strip():
            n = words(de["title"])
            if not 1 <= n <= 7:
                errors.append(f"{where}: title hat {n} Wörter: {de['title']!r}")
        if isinstance(de.get("reflection"), str) and de["reflection"].strip():
            n = words(de["reflection"])
            if not 30 <= n <= 90:
                errors.append(f"{where}: reflection hat {n} Wörter")
        if isinstance(de.get("practice"), str) and de["practice"].strip():
            n = words(de["practice"])
            if n > 28:
                errors.append(f"{where}: practice hat {n} Wörter")
        if isinstance(de.get("quote"), str) and de["quote"].strip():
            n = words(de["quote"])
            if n < 4:
                errors.append(f"{where}: quote hat nur {n} Wörter")
        if isinstance(de.get("cite"), str) and de["cite"].strip():
            if re.search(r"\b(Meditations|Enchiridion|Discourses|Letters|Marcus Aurelius|Epictetus)\b", de["cite"]):
                errors.append(f"{where}: cite noch englisch: {de['cite']!r}")


def main() -> int:
    errors: list[str] = []
    out_de, out_en = [], []
    total = 0
    for m in range(1, 13):
        en = load_month(EN_DIR, m)
        de = load_month(DE_DIR, m)
        validate(en, de, m, errors)
        total += len(de.get("entries") or [])
        out_de.append({
            "month": m,
            "name": de.get("name") or MONTHS_DE[m - 1],
            "theme": de.get("theme", ""),
            "intro": de.get("intro", ""),
            "entries": [
                {k: e.get(k) for k in ("id", "month", "day", "title", "quote", "cite", "src", "uid", "reflection", "practice")}
                for e in (de.get("entries") or [])
            ],
        })
        out_en.append({
            "month": m,
            "name": en.get("name") or MONTHS_EN[m - 1],
            "theme": en.get("theme", ""),
            "intro": en.get("intro", ""),
            "entries": [
                {k: e.get(k) for k in ("id", "month", "day", "title", "quote", "cite", "src", "uid", "reflection", "practice")}
                for e in (en.get("entries") or [])
            ],
        })
    if total != 366:
        errors.append(f"Gesamt: {total} Einträge statt 366")
    if errors:
        print(f"BUILD FEHLGESCHLAGEN: {len(errors)} Problem(e)")
        for e in errors[:80]:
            print("  x", e)
        if len(errors) > 80:
            print(f"  … und {len(errors) - 80} weitere")
        return 1

    body_de = json.dumps(out_de, ensure_ascii=False, separators=(",", ":"))
    body_en = json.dumps(out_en, ensure_ascii=False, separators=(",", ":"))

    h = hashlib.sha256(body_de.encode("utf-8") + body_en.encode("utf-8"))
    for name in APP_FILES:
        p = SITE / name
        if not p.exists():
            print(f"FEHLER: {p} fehlt")
            return 1
        h.update(p.read_bytes())
    version = h.hexdigest()[:10]

    DATA.mkdir(parents=True, exist_ok=True)
    for name, body in (("entries.de.json", body_de), ("entries.en.json", body_en)):
        payload = '{"version":"%s","months":%s}' % (version, body)
        (DATA / name).write_text(payload, encoding="utf-8")
        print(f"geschrieben: site/data/{name} ({(DATA / name).stat().st_size // 1024} KB)")

    sw = SITE / "sw.js"
    src = sw.read_text(encoding="utf-8")
    src2, n = re.subn(r'const VERSION = "[^"]*";', f'const VERSION = "{version}";', src, count=1)
    if n != 1:
        print("FEHLER: VERSION-Zeile in sw.js nicht gefunden")
        return 1
    sw.write_text(src2, encoding="utf-8", newline="\n")
    print(f"BUILD OK: {total} Einträge, Version {version} in sw.js gestempelt")
    return 0


if __name__ == "__main__":
    sys.exit(main())
