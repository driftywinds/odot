"""Extract Odot's English message IDs. Run from any directory with Python 3.10+."""
import argparse
import ast
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "lib/src/i18n/odot"
SOURCE = APP / "en.json"
# Translation calls use a single quoted literal. Dynamic values belong in
# named placeholders. Use msg() at the definition of a label translated later.
CALL = re.compile(r"""(?<![\w.])(?:(?:l10n|i18n)\.)?(?:msg|t)\(\s*('(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*")\s*(?=[,)])""")


def messages():
    result = set()
    for path in (ROOT / "lib").rglob("*.dart"):
        text = path.read_text(encoding="utf-8")
        code = "\n".join(line for line in text.splitlines()
                         if not line.lstrip().startswith("//"))
        for match in CALL.finditer(code):
            literal = match.group(1)
            if "$" in literal:
                raise SystemExit(f"{path}: use named placeholders in {literal}")
            result.add(ast.literal_eval(literal))
    return {key: key for key in sorted(result)}


def unique(pairs):
    data = {}
    for key, value in pairs:
        if key in data:
            raise SystemExit(f"Duplicate message: {key}")
        if not isinstance(value, str) or not value.strip():
            raise SystemExit(f"Empty or invalid translation: {key}")
        data[key] = value
    return data


def read(path):
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Fail on stale catalogs")
    parser.add_argument("--missing", metavar="CODE", help="Print untranslated English entries as JSON")
    args = parser.parse_args()
    source = messages()
    if args.missing:
        if not re.fullmatch("[a-z]{2}", args.missing):
            parser.error("Use a two-letter language code")
        entries = read(APP / f"{args.missing}.json")
        print(json.dumps({k: k for k in source if k not in entries}, ensure_ascii=False, indent=2))
        return
    if args.check:
        if read(SOURCE) != source:
            raise SystemExit("Regenerate English messages with python tool/localize.py")
    else:
        APP.mkdir(exist_ok=True)
        SOURCE.write_bytes((json.dumps(source, ensure_ascii=False, indent=2) + "\n").encode())
    for path in sorted(APP.glob("*.json")):
        if path == SOURCE:
            continue
        entries = read(path)
        obsolete = entries.keys() - source.keys()
        if obsolete:
            raise SystemExit(f"{path}: obsolete keys {sorted(obsolete)}")
        print(f"{path.stem}: {len(entries)} of {len(source)} messages")


if __name__ == "__main__":
    main()
