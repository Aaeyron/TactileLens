# GUIDE: Automatic tests for formula review serialization. Run with: python -m unittest discover -s . -p "test_*.py" (in ai_service).
# TAGALOG: Awtomatikong test para sa formula review serialization. Tinitiyak na tama pa rin ang code.

import unittest
from unittest.mock import patch

from services.braille.braille_translation_service import BrailleTranslationService
from services.braille.formula_braille_guard import ROOT_REASON
from services.braille.test_formula_braille_guard import ROOT_CASES
from services.ocr.paddleocr_vl_service import PaddleOcrVlService

try:
    _LIBLOUIS = BrailleTranslationService()
except FileNotFoundError:
    _LIBLOUIS = None

ROOT_TABLE = "<table><tr><td>x</td><td>√x</td></tr><tr><td>4</td><td>2</td></tr></table>"
ROOT_TABLE_TEXT = "Table\nRow 1: x; √x\nRow 2: 4; 2\nEnd table"


class _RecordingTranslator:
    def __init__(self):
        self.calls = []

    def translate_block(self, content, *, is_formula, is_table=False):
        self.calls.append(content)
        return {
            "success": True,
            "code": "nemeth" if is_formula or is_table else "ueb",
            "content": "BRAILLE",
            "error": None,
        }


def _service():
    service = PaddleOcrVlService.__new__(PaddleOcrVlService)
    service.debug_blocks = False
    service._braille_translator = _RecordingTranslator()
    return service


def _block(label, content):
    return {
        "block_label": label,
        "block_content": content,
        "block_bbox": [0, 0, 10, 10],
        "block_id": 0,
        "block_order": 1,
    }


ROOT_LATEX = r" $$ \sqrt{x}=3 $$ "

HELD_LATEX = (
    r" $$ \begin{aligned}&2y+3\quad&Add three\\&5\quad&Answer"
    r"\end{aligned} $$ "
)


class FormulaReviewSerializationTests(unittest.TestCase):
    def test_formula_with_english_text_gets_braille_and_no_note(self):
        # Online output has no review notes: English text in a formula is
        # translated as the rules give it.
        service = _service()

        block = service._serialize_block(
            _block("display_formula", HELD_LATEX),
            fallback_id=0,
            fallback_order=0,
        )

        self.assertEqual(len(service._braille_translator.calls), 1)
        self.assertFalse(block["needs_review"])
        self.assertEqual(block["review_reason"], "")
        self.assertTrue(block["braille_success"])
        self.assertEqual(block["braille_content"], "BRAILLE")
        self.assertEqual(block["braille_code"], "nemeth")
        self.assertEqual(block["raw_content"], HELD_LATEX.strip())

    def test_a_held_instruction_and_fraction_reads_cleanly(self):
        # Shaped like the reported block: an instruction line and a
        # fraction read as one formula. Still no Braille.
        latex = (
            r"$$ Example: Perform the division and simplify your answer. "
            r"\frac{2\sqrt{5}-4}{7} $$"
        )
        service = _service()

        block = service._serialize_block(
            _block("display_formula", latex),
            fallback_id=0,
            fallback_order=0,
        )

        self.assertTrue(block["needs_review"])
        self.assertEqual(service._braille_translator.calls, [])
        self.assertEqual(block["braille_content"], "")
        self.assertEqual(
            block["normalized_content"],
            "Example: Perform the division and simplify your answer. (2√5 − 4)/7",
        )
        self.assertEqual(block["raw_content"], latex.strip())

    # Add the teacher's real held block here when available:
    # def test_reported_block(self): ...

    def test_online_output_has_no_review_notes(self):
        # Malformed math, math outside General Algebra, unsupported LaTeX
        # and math read as text all get the Braille the rules give.
        service = _service()

        for label, content in (
            ("display_formula", " $$ 3x+=5 $$ "),
            ("display_formula", r" $$ \int_{0}^{1} x^{2} dx $$ "),
            ("display_formula", r" $$ \boxed{x=2} $$ "),
            ("text", " $ 3x + 5 = 20 $ "),
        ):
            with self.subTest(content=content):
                block = service._serialize_block(
                    _block(label, content), fallback_id=0, fallback_order=0
                )
                self.assertFalse(block["needs_review"])
                self.assertEqual(block["review_reason"], "")
                self.assertEqual(block["braille_content"], "BRAILLE")

    def test_a_root_keeps_only_the_root_reason(self):
        service = _service()

        block = service._serialize_block(
            _block("display_formula", r" $$ \boxed{\sqrt{x}} $$ "),
            fallback_id=0,
            fallback_order=0,
        )

        self.assertTrue(block["needs_review"])
        self.assertEqual(block["review_reason"], ROOT_REASON)
        self.assertEqual(block["braille_content"], "")
        self.assertEqual(service._braille_translator.calls, [])

    def test_supported_formula_is_translated(self):
        service = _service()

        block = service._serialize_block(
            _block("display_formula", " $$ x-5=12 $$ "),
            fallback_id=0,
            fallback_order=0,
        )

        self.assertEqual(service._braille_translator.calls, ["x-5=12"])
        self.assertFalse(block["needs_review"])
        self.assertEqual(block["review_reason"], "")
        self.assertTrue(block["braille_success"])

    def test_text_and_tables_are_not_reviewed(self):
        service = _service()

        for label, content in (
            ("text", "Write the answer when you are ready."),
            ("table", "<table><tr><td>a</td><td>b</td></tr></table>"),
        ):
            with self.subTest(label=label):
                block = service._serialize_block(
                    _block(label, content),
                    fallback_id=0,
                    fallback_order=0,
                )

                self.assertFalse(block["needs_review"])
                self.assertEqual(block["review_reason"], "")

        self.assertEqual(len(service._braille_translator.calls), 2)

    def test_a_formula_with_a_root_is_held(self):
        service = _service()

        block = service._serialize_block(
            _block("display_formula", r" $$ \sqrt{9}=3 $$ "),
            fallback_id=0,
            fallback_order=0,
        )

        self.assertEqual(service._braille_translator.calls, [])
        self.assertTrue(block["needs_review"])
        self.assertEqual(block["review_reason"], ROOT_REASON)
        self.assertFalse(block["braille_success"])
        self.assertEqual(block["braille_content"], "")
        self.assertEqual(block["braille_error"], f"Needs review: {ROOT_REASON}")
        self.assertEqual(block["normalized_content"], "√9 = 3")
        self.assertEqual(block["raw_content"], r"$$ \sqrt{9}=3 $$")

    def test_a_table_with_a_root_keeps_its_row_text(self):
        service = _service()

        block = service._serialize_block(
            _block("table", ROOT_TABLE),
            fallback_id=0,
            fallback_order=0,
        )

        self.assertEqual(service._braille_translator.calls, [])
        self.assertTrue(block["is_table"])
        self.assertTrue(block["needs_review"])
        self.assertEqual(block["review_reason"], ROOT_REASON)
        self.assertFalse(block["braille_success"])
        self.assertEqual(block["braille_content"], "")
        # The row text, never the raw HTML.
        self.assertEqual(block["normalized_content"], ROOT_TABLE_TEXT)
        self.assertEqual(block["table_rows"], [["x", "√x"], ["4", "2"]])
        self.assertEqual(block["raw_content"], ROOT_TABLE)

    @unittest.skipIf(_LIBLOUIS is None, "Liblouis runtime not installed")
    def test_no_root_reaches_braille_as_an_escape(self):
        # Liblouis writes an undefined character as '\x221a', shown in
        # Braille cells as ⠄⡳⠭⠆⠆⠂⠁⠄.
        service = PaddleOcrVlService.__new__(PaddleOcrVlService)
        service.debug_blocks = False
        service._braille_translator = _LIBLOUIS

        cases = [("display_formula", latex) for latex in ROOT_CASES]
        cases.append(("table", ROOT_TABLE))

        for label, content in cases:
            with self.subTest(content=content):
                block = service._serialize_block(
                    _block(label, content),
                    fallback_id=0,
                    fallback_order=0,
                )

                self.assertTrue(block["needs_review"])

                for escape in ("⡳", "'\\x", "\\x"):
                    self.assertNotIn(escape, block["braille_content"])

    def test_guard_counts_are_logged(self):
        service = _service()
        service._guard_counts_lock = __import__("threading").Lock()
        service._blocks_checked = 0
        service._blocks_held = 0

        blocks = [
            service._serialize_block(
                _block("display_formula", latex),
                fallback_id=index,
                fallback_order=index,
            )
            for index, latex in enumerate((ROOT_LATEX, " $$ x-5=12 $$ "))
        ]

        service._log_formula_reviews(blocks)
        service._log_formula_reviews(blocks)

        self.assertEqual(service._blocks_checked, 4)
        self.assertEqual(service._blocks_held, 2)

    def test_held_tables_are_counted_and_logged(self):
        service = _service()
        service._guard_counts_lock = __import__("threading").Lock()
        service._blocks_checked = 0
        service._blocks_held = 0

        blocks = [
            service._serialize_block(_block(label, content), fallback_id=i, fallback_order=i)
            for i, (label, content) in enumerate(
                (
                    ("display_formula", ROOT_LATEX),
                    ("display_formula", " $$ x-5=12 $$ "),
                    ("table", ROOT_TABLE),
                    ("table", "<table><tr><td>a</td></tr></table>"),
                    ("text", "Write the answer."),
                )
            )
        ]

        with patch("builtins.print") as printed:
            service._log_formula_reviews(blocks)

        # Two formulas and two tables are checked; one of each is held.
        self.assertEqual(service._blocks_checked, 4)
        self.assertEqual(service._blocks_held, 2)

        summary = printed.call_args_list[0].args[0]
        self.assertIn("held 2 of 4 blocks for review", summary)
        self.assertIn("formulas 1 of 2", summary)
        self.assertIn("tables 1 of 2", summary)


if __name__ == "__main__":
    unittest.main()
