"""Check a Crowdin PR against the base of GitHub's test merge commit."""
import json
from pathlib import Path
import re
import subprocess

from localize import APP, ROOT, SOURCE, read, unique


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT).decode("utf-8")


def check_export(base="HEAD^1"):
    folder = APP.relative_to(ROOT).as_posix()
    tracked = git("ls-tree", "-r", "-z", "--name-only", base, "--", folder)
    targets = {
        name for name in tracked.split("\0")
        if re.fullmatch(rf"{folder}/[a-z]{{2}}\.json", name)
        and name != SOURCE.relative_to(ROOT).as_posix()
    }
    changed = git("diff", "--no-renames", "--name-only", "-z", base, "HEAD")
    for name in filter(None, changed.split("\0")):
        path = ROOT / name
        if name not in targets or path.is_symlink() or not path.is_file():
            raise SystemExit(f"Crowdin may only update existing target catalogs: {name}")
        before = json.loads(git("show", f"{base}:{name}"), object_pairs_hook=unique)
        after = read(path)
        removed = before.keys() - after.keys()
        if removed:
            raise SystemExit(f"{name}: lost {len(removed)} translations. Check import and approval settings.")
        # Existing intentional matches (OK, P1, etc.) survive the initial import.
        copied = [k for k, v in after.items() if k == v and before.get(k) != v]
        if copied:
            raise SystemExit(f"{name}: {len(copied)} new English copies. Enable Skip untranslated strings or review intentional matches separately.")


if __name__ == "__main__":
    check_export()
