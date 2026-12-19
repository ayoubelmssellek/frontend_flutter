"""Scan the main app for missing translation keys.

Compares assets/translations/ar.json, en.json, and fr.json.
Collects keys used in lib Dart files:
  'some.key'.tr()
  srTr('key')            -> service_requests.key
  _qaTr('key')           -> home_page.key
  _umTr/_depTr/_browseTr -> market_catalog.key
  _giftTr('key')         -> gift_delivery.key
  _tr/_favTr/_mTr/...    -> the key as written

Exit 0 when ar, en, and fr all have every used key and the three files share
the same key set. Exit 1 when a used key or a language key is missing.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / "lib"
TRANS = ROOT / "assets" / "translations"
LANGS = ("ar", "en", "fr")

PREFIX_HELPERS = {
    "srTr": "service_requests.",
    "_qaTr": "home_page.",
    "_umTr": "market_catalog.",
    "_depTr": "market_catalog.",
    "_browseTr": "market_catalog.",
    "_giftTr": "gift_delivery.",
}

PLAIN_HELPERS = (
    "_tr",
    "_favTr",
    "_mTr",
    "_ageTr",
    "_infoTr",
    "_offerTr",
    "_vpTr",
    "orderTr",
)

TR_CALL = re.compile(
    r"""(?:'([^']+)'|"([^"]+)")\s*\.\s*tr\s*\("""
)
HELPER_CALL = re.compile(
    r"""\b("""
    + "|".join(list(PREFIX_HELPERS) + list(PLAIN_HELPERS))
    + r""")\s*\(\s*(?:'([^']+)'|"([^"]+)")"""
)
KEY_SHAPE = re.compile(r"^[A-Za-z][A-Za-z0-9_.]*$")


def flatten(node: object, prefix: str = "") -> set[str]:
    keys: set[str] = set()
    if isinstance(node, dict):
        for name, value in node.items():
            path = f"{prefix}.{name}" if prefix else str(name)
            if isinstance(value, dict):
                keys |= flatten(value, path)
            else:
                keys.add(path)
                if prefix:
                    keys.add(prefix)
    elif prefix:
        keys.add(prefix)
    return keys


def load_lang(code: str) -> set[str]:
    path = TRANS / f"{code}.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    return flatten(data)


def dart_files() -> list[Path]:
    return sorted(p for p in LIB.rglob("*.dart") if p.is_file())


def used_keys() -> dict[str, list[str]]:
    found: dict[str, list[str]] = {}
    for path in dart_files():
        text = path.read_text(encoding="utf-8")
        rel = path.relative_to(ROOT).as_posix()
        for match in TR_CALL.finditer(text):
            key = match.group(1) or match.group(2)
            if key and KEY_SHAPE.match(key) and "." in key:
                found.setdefault(key, []).append(rel)
        for match in HELPER_CALL.finditer(text):
            helper = match.group(1)
            raw = match.group(2) or match.group(3)
            if not raw or not KEY_SHAPE.match(raw):
                continue
            key = PREFIX_HELPERS.get(helper, "") + raw
            if "." not in key:
                continue
            found.setdefault(key, []).append(rel)
    return found


def main() -> int:
    langs = {code: load_lang(code) for code in LANGS}
    used = used_keys()
    missing_used: list[str] = []
    lang_gaps: list[str] = []

    for key, files in sorted(used.items()):
        absent = [code for code in LANGS if key not in langs[code]]
        if absent:
            where = ", ".join(sorted(set(files))[:3])
            missing_used.append(f"{key}  missing in {', '.join(absent)}  ({where})")

    union = set().union(*langs.values())
    for key in sorted(union):
        absent = [code for code in LANGS if key not in langs[code]]
        if absent:
            present = [code for code in LANGS if key in langs[code]]
            lang_gaps.append(
                f"{key}  in {', '.join(present)}  missing in {', '.join(absent)}"
            )

    print(f"Used keys  {len(used)}")
    print(f"ar {len(langs['ar'])}  en {len(langs['en'])}  fr {len(langs['fr'])}")
    print()
    print(f"USED KEY MISSING  {len(missing_used)}")
    for row in missing_used:
        print(f"  {row}")
    print()
    print(f"LANGUAGE KEY GAP  {len(lang_gaps)}")
    for row in lang_gaps:
        print(f"  {row}")
    print()

    if missing_used or lang_gaps:
        print("translation scan failed")
        return 1
    print("translation scan passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
