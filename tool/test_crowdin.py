import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import check_crowdin as checks


class CrowdinExportTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        folder = self.root / "lib/src/i18n/odot"
        folder.mkdir(parents=True)
        self.source = folder / "en.json"
        self.target = folder / "de.json"
        paths = patch.multiple(
            checks, ROOT=self.root, APP=folder, SOURCE=self.source
        )
        paths.start()
        self.addCleanup(paths.stop)
        self.git("init", "-q")
        self.source.write_text(json.dumps({"OK": "OK", "Hi": "Hi", "Bye": "Bye"}))
        self.target.write_text(json.dumps({"OK": "OK", "Hi": "Hallo"}))
        self.commit()

    def git(self, *args):
        subprocess.run(
            ["git", "-c", "user.name=Test", "-c", "user.email=test@example.org",
             "-c", "commit.gpgsign=false", *args],
            cwd=self.root, check=True,
        )

    def commit(self):
        self.git("add", ".")
        self.git("commit", "-qm", "catalog")

    def test_translation_and_existing_source_match(self):
        self.target.write_text(json.dumps({"OK": "OK", "Hi": "Hallo", "Bye": "Tschüss"}))
        self.commit()
        checks.check_export()

    def test_missing_draft(self):
        self.target.write_text('{"OK": "OK"}')
        self.commit()
        with self.assertRaisesRegex(SystemExit, "lost"):
            checks.check_export()

    def test_english_filler(self):
        self.target.write_text('{"OK": "OK", "Hi": "Hallo", "Bye": "Bye"}')
        self.commit()
        with self.assertRaisesRegex(SystemExit, "English copies"):
            checks.check_export()

    def test_source_change(self):
        self.source.write_text("{}")
        self.commit()
        with self.assertRaisesRegex(SystemExit, "existing target"):
            checks.check_export()

    def test_removed_language(self):
        self.target.unlink()
        self.commit()
        with self.assertRaisesRegex(SystemExit, "existing target"):
            checks.check_export()

    def test_unknown_target(self):
        self.target.with_name("xx.json").write_text("{}")
        self.commit()
        with self.assertRaisesRegex(SystemExit, "existing target"):
            checks.check_export()
