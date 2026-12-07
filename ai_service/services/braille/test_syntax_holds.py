"""Online holds for malformed math, math outside General Algebra, and
math read as text (services/braille/syntax_holds.py)."""

import unittest

from services.braille import syntax_holds as holds
from services.braille.syntax_holds import review_syntax
from services.ocr.paddleocr_vl_service import PaddleOcrVlService


def held(raw, is_formula=True):
    return review_syntax(raw, is_formula=is_formula)


class MalformedMathTests(unittest.TestCase):
    def test_malformed_formulas_are_held(self):
        cases = {
            "$$ 3x+=5 $$": "operator next to = < >",
            "$$ (2x+3=7 $$": "unbalanced brackets",
            "$$ 5\\div\\div2 $$": "doubled operator",
            "$$ x==4 $$": "doubled relation sign",
            "$$ 2x+ $$": "operator with nothing after it",
            "$$ (\\times 2) $$": "operator with nothing before it",
            "$$ -(--x) $$": "doubled operator",
            "$$ x+3) $$": "unbalanced brackets",
            "$$ \\frac{x+1}{2 $$": "unbalanced brackets",
            "$$ \\{1, 2 $$": "unbalanced brackets",
            "$$ y=\\times 3 $$": "operator next to = < >",
        }
        for raw, problem in cases.items():
            with self.subTest(raw=raw):
                review = held(raw)
                self.assertTrue(review.needs_review)
                self.assertIn(holds.MALFORMED, review.categories)
                self.assertIn(problem, review.reason)

    def test_valid_algebra_is_not_held(self):
        for raw in [
            "$$ 2(x-4)=3x+1 $$",
            "$$ x^{2}-5x+6=0 $$",
            "$$ \\frac{2x+1}{3}=5 $$",
            "$$ 3\\times-2=-6 $$",
            "$$ x+-3 $$",
            "$$ x=\\pm 3 $$",
            "$$ -x^{2}-3x+4 $$",
            "$$ x\\in[2, 5) $$",
            "$$ (-\\infty, 3] $$",
            "$$ \\left( \\frac{p}{2} \\right)^{6} $$",
            "$$ \\begin{aligned}f(-x)&=(-x)^{2}+3(-x)-4\\\\&=x^{2}-3x-4\\end{aligned} $$",
            "$$ a)\\ x+2=5 $$",
            "$$ 12.\\ 3x-1 \\geq 8 $$",
            "$$ f( \\quad )=( \\quad )^{2} $$",
            "$$ \\{1, 2, 3\\} $$",
            "$$ 2x+3\\text{ when }x=1 $$",
            "$$ \\frac{-b\\pm\\sqrt{b^{2}-4ac}}{2a} $$",
        ]:
            with self.subTest(raw=raw):
                self.assertFalse(held(raw).needs_review, held(raw).reason)


class OutOfScopeTests(unittest.TestCase):
    def test_commands_and_symbols_outside_general_algebra_are_held(self):
        for raw, is_formula, shown in [
            ("$ \\int_{0}^{1} x^{2} dx $", True, "\\int"),
            ("$$ \\sum_{n=1}^{10}n^{2} $$", True, "\\sum"),
            ("$$ \\lim_{x\\to 0} x $$", True, "\\lim"),
            ("$$ \\frac{\\partial f}{\\partial x} $$", True, "\\partial"),
            ("$ \\nabla f(x, y) $", False, "\\nabla"),
            ("∫ x dx", False, "∫"),
        ]:
            with self.subTest(raw=raw):
                review = held(raw, is_formula)
                self.assertTrue(review.needs_review)
                self.assertIn(holds.OUT_OF_SCOPE, review.categories)
                self.assertIn(shown, review.reason)

    def test_infinity_in_an_interval_is_allowed(self):
        self.assertFalse(held("$$ (-\\infty, 3] $$").needs_review)


class MathAsTextTests(unittest.TestCase):
    def test_text_blocks_that_are_only_math_are_held(self):
        for raw in [
            "$ 3x + 5 = 20 $",
            "$$ (a^{3}b^{2})^{2} $$",
            "4x-7<9",
            "(x+1)(x+3)",
            "13)  $ 2a^{2} + 3a + 14 = 6 $",
            "m)  $ 2x $ n)  $ 3x-1=2 $",
            "21. 3⁻³",
        ]:
            with self.subTest(raw=raw):
                review = held(raw, is_formula=False)
                self.assertTrue(review.needs_review)
                self.assertEqual(review.categories, (holds.MATH_AS_TEXT,))
                self.assertEqual(review.reason, holds.MATH_AS_TEXT_REASON)

    def test_ordinary_text_is_not_held(self):
        for raw in [
            "Solve each equation for x.",
            "Solve $ 3x+5=20 $ for x.",
            "13.",
            "(7)",
            "a)",
            "For more about factors and terms, see Guide: Factorization.",
            "of what value is substituted in for t, so h(60) = 0.",
            "Exercise 2.1",
            "",
        ]:
            with self.subTest(raw=raw):
                self.assertFalse(held(raw, is_formula=False).needs_review)

    def test_inline_math_in_a_sentence_is_still_checked(self):
        review = held("Solve $ 3x+=5 $ for x.", is_formula=False)
        self.assertTrue(review.needs_review)
        self.assertIn(holds.MALFORMED, review.categories)


class _RecordingTranslator:
    def __init__(self):
        self.calls = []

    def translate_block(self, content, *, is_formula, is_table=False):
        self.calls.append(content)
        return {
            "success": True,
            "code": "nemeth" if is_formula or is_table else "ueb",
            "content": "⠃⠗⠇",
            "error": None,
        }


def _serialize(label, content):
    translator = _RecordingTranslator()
    service = PaddleOcrVlService.__new__(PaddleOcrVlService)
    service.debug_blocks = False
    service._braille_translator = translator
    block = service._serialize_block(
        {
            "block_label": label,
            "block_content": content,
            "block_bbox": [0, 0, 10, 10],
            "block_id": 0,
            "block_order": 1,
        },
        fallback_id=0,
        fallback_order=1,
    )
    return block, translator


class ServiceTests(unittest.TestCase):
    def test_math_read_as_text_keeps_its_braille_with_a_note(self):
        block, translator = _serialize("text", "$ 3x + 5 = 20 $")
        self.assertTrue(block["needs_review"])
        self.assertEqual(block["braille_content"], "⠃⠗⠇")
        self.assertEqual(block["braille_code"], "ueb")
        self.assertEqual(block["review_reason"], holds.MATH_AS_TEXT_REASON)
        self.assertEqual(len(translator.calls), 1)

    def test_malformed_formula_keeps_its_braille_with_a_note(self):
        block, translator = _serialize("display_formula", "$$ 3x+=5 $$")
        self.assertTrue(block["needs_review"])
        self.assertEqual(block["braille_code"], "nemeth")
        self.assertEqual(block["braille_content"], "⠃⠗⠇")
        self.assertIn("malformed math", block["review_reason"])
        self.assertEqual(len(translator.calls), 1)

    def test_a_root_is_still_withheld(self):
        block, translator = _serialize("display_formula", "$$ \\sqrt{x+4}=5 $$")
        self.assertTrue(block["needs_review"])
        self.assertEqual(block["braille_content"], "")
        self.assertEqual(translator.calls, [])

    def test_escape_cells_are_withheld_even_on_a_flagged_block(self):
        class EscapeTranslator(_RecordingTranslator):
            def translate_block(self, content, *, is_formula, is_table=False):
                result = super().translate_block(content, is_formula=is_formula)
                result["content"] = "⠼⣿"  # a cell with dots 7 and 8
                return result

        service = PaddleOcrVlService.__new__(PaddleOcrVlService)
        service.debug_blocks = False
        service._braille_translator = EscapeTranslator()
        block = service._serialize_block(
            {
                "block_label": "display_formula",
                "block_content": "$$ 3x+=5 $$",
                "block_bbox": [0, 0, 10, 10],
                "block_id": 0,
                "block_order": 1,
            },
            fallback_id=0,
            fallback_order=1,
        )
        self.assertTrue(block["needs_review"])
        self.assertEqual(block["braille_content"], "")
        self.assertIn("malformed math", block["review_reason"])
        self.assertIn("don't support", block["review_reason"])

    def test_valid_formula_and_text_are_translated(self):
        block, translator = _serialize("display_formula", "$$ 2(x-4)=3x+1 $$")
        self.assertFalse(block["needs_review"])
        self.assertEqual(len(translator.calls), 1)

        block, translator = _serialize("text", "Solve each equation for x.")
        self.assertFalse(block["needs_review"])
        self.assertEqual(len(translator.calls), 1)

    def test_existing_guard_reason_comes_first(self):
        block, _ = _serialize("display_formula", "$$ \\sqrt{x+4}=5 $$")
        self.assertIn("root", block["review_reason"])
        self.assertNotIn("malformed", block["review_reason"])


if __name__ == "__main__":
    unittest.main()
