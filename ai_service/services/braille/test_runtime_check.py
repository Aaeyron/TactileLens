# GUIDE: Automatic tests for runtime check. Run with: python -m unittest discover -s . -p "test_*.py" (in ai_service).
# TAGALOG: Awtomatikong test para sa runtime check. Tinitiyak na tama pa rin ang code.

"""runtime_check.py against the Liblouis this machine uses."""

import unittest
from unittest import mock

from services.braille import runtime_check
from services.braille.braille_translation_service import (
    BrailleTranslationService,
)

try:
    BrailleTranslationService()
    _LIBLOUIS = True
except FileNotFoundError:
    _LIBLOUIS = False


class RuntimeCheckTests(unittest.TestCase):
    @unittest.skipUnless(_LIBLOUIS, "Liblouis runtime not installed")
    def test_the_tested_liblouis_passes(self):
        self.assertEqual(runtime_check.problems(), [])
        self.assertEqual(runtime_check.main(), 0)

    def test_a_translator_that_fails_is_reported(self):
        class Broken:
            def translate_text(self, content):
                raise RuntimeError("unrecognized option '--display-table'")

            def translate_formula(self, content):
                return ""

        with mock.patch.object(
            runtime_check, "BrailleTranslationService", Broken
        ):
            found = runtime_check.problems()
            self.assertEqual(runtime_check.main(), 1)

        self.assertEqual(len(found), 2)
        self.assertIn("--display-table", found[0])
        self.assertIn("expected", found[1])

    def test_a_missing_liblouis_is_reported(self):
        def missing():
            raise FileNotFoundError("lou_translate not found")

        with mock.patch.object(
            runtime_check, "BrailleTranslationService", missing
        ):
            found = runtime_check.problems()

        self.assertEqual(len(found), 1)
        self.assertIn("could not be loaded", found[0])


if __name__ == "__main__":
    unittest.main()
