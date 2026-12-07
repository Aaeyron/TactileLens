"""Online-only review notes for math that is malformed, outside General Algebra,
or read as plain text.

Found by the objective test of 2026-12-07 on the live service: these were
all shown as Braille although they should not be.

- Malformed math: an unclosed bracket "(2x + 3 = 7", a dangling operator
  "3x + = 5", a doubled operator "5 ÷ ÷ 2". Braille of a malformed
  expression is never right, so the block is held.
- Math outside General Algebra (integrals, sums, products, limits, nabla,
  partial derivatives). The Braille path was never checked for these.
- A text block that holds only math, such as "$ 3x + 5 = 20 $" or
  "4x-7<9". The layout model labels it text, so it would be translated
  with UEB instead of Nemeth (sending it to Nemeth is an output change
  for the Braille expert).

These are flags: the service still produces the Braille and shows it with
the reason as a "Needs review" note (only roots and symbols the tables do
not define are withheld; see PaddleOcrVlService). A false flag only means a
teacher checks the block. The offline app does not have these checks yet.
"""

import re
from typing import Final

from services.braille.formula_braille_guard import NO_REVIEW, FormulaReview

MALFORMED: Final[str] = "malformed_math"
OUT_OF_SCOPE: Final[str] = "outside_general_algebra"
MATH_AS_TEXT: Final[str] = "math_read_as_text"

MATH_AS_TEXT_REASON: Final[str] = (
    "math read as text: this part is in UEB, not Nemeth"
)

# LaTeX commands and printed symbols outside General Algebra.
OUT_OF_SCOPE_COMMANDS: Final[frozenset[str]] = frozenset(
    {
        "int", "iint", "iiint", "oint", "nabla", "partial", "sum", "prod",
        "coprod", "lim", "limsup", "liminf", "bigcup", "bigcap",
    }
)
OUT_OF_SCOPE_SYMBOLS: Final[str] = "∫∬∭∮∇∂∑∏"

_REPLACEMENTS: Final[tuple[tuple[str, str], ...]] = (
    (r"\div", "÷"),
    (r"\times", "×"),
    (r"\cdot", "·"),
    (r"\pm", "±"),
    (r"\mp", "∓"),
    (r"\leq", "≤"),
    (r"\le", "≤"),
    (r"\geq", "≥"),
    (r"\ge", "≥"),
    (r"\neq", "≠"),
    (r"\ne", "≠"),
    (r"\approx", "≈"),
    (r"\lt", "<"),
    (r"\gt", ">"),
    ("−", "-"),
    ("–", "-"),
)

_DISPLAY = re.compile(r"\$\$(.+?)\$\$", re.S)
_INLINE = re.compile(r"(?<!\$)\$([^$]+?)\$(?!\$)")
_TEXT_GROUP = re.compile(
    r"\\(?:text|textrm|textbf|textit|mbox|mathrm|mathbf|mathit|operatorname)"
    r"\s*\{[^{}]*\}"
)
_ENVIRONMENT = re.compile(r"\\(?:begin|end)\s*\{[^{}]*\}(?:\{[lcr|]*\})?")
_SPACING = re.compile(r"\\(?:left|right|big|Big|bigg|Bigg)[lrm]?|\\(?:quad|qquad|[,;:! ])")
_COMMAND = re.compile(r"\\([A-Za-z]+)")
_ROW_BREAK = re.compile(r"\\\\")
_ITEM_LABEL = re.compile(r"^\s*\(?[A-Za-z0-9]{1,3}[).]\s*(?=\S)")

_BINARY = "+×÷·"
_RELATIONS = "=<>≤≥≠≈"
_OPENERS = "([⦃"
_CLOSERS = ")]⦄"

_MALFORMED_PATTERNS: Final[tuple[tuple[re.Pattern[str], str], ...]] = (
    # Two operators in a row: "÷÷", "++", "×÷", "-+", "--". A minus after
    # another operator ("3 × -2", "x + -3") is a negative number and allowed.
    (re.compile(rf"[{_BINARY}][{_BINARY}]|-[{_BINARY}-]"), "doubled operator"),
    # Two relations in a row: "==", "<>".
    (re.compile(rf"[{_RELATIONS}][{_RELATIONS}]"), "doubled relation sign"),
    # Operator next to a relation: "3x + = 5", "x = × 2".
    (
        re.compile(rf"[{_BINARY}±∓-][{_RELATIONS}]|[{_RELATIONS}][{_BINARY}]"),
        "operator next to = < >",
    ),
    # Operator with nothing after it: "3x +", "(x + )".
    (re.compile(rf"[{_BINARY}±∓-](?:$|[{re.escape(_CLOSERS)}}}])"), "operator with nothing after it"),
    # Operator with nothing before it: "( × 2)", "× 3" at the start.
    (re.compile(rf"(?:^|[{re.escape(_OPENERS)}{{])[{_BINARY}]"), "operator with nothing before it"),
)


def review_syntax(raw_content: str, *, is_formula: bool) -> FormulaReview:
    """Check one non-table block before it is translated."""

    if not isinstance(raw_content, str) or not raw_content.strip():
        return NO_REVIEW

    findings: list[tuple[str, str]] = []

    out_of_scope = _out_of_scope(raw_content)

    if out_of_scope:
        findings.append(
            (
                OUT_OF_SCOPE,
                "outside General Algebra: " + ", ".join(out_of_scope),
            )
        )

    segments = math_segments(raw_content, is_formula=is_formula)

    problems = sorted({problem for segment in segments for problem in _malformed(segment)})

    if problems:
        findings.append((MALFORMED, "malformed math: " + ", ".join(problems)))

    if not is_formula and not findings and is_only_math(raw_content):
        findings.append((MATH_AS_TEXT, MATH_AS_TEXT_REASON))

    if not findings:
        return NO_REVIEW

    return FormulaReview(
        needs_review=True,
        categories=tuple(category for category, _ in findings),
        reason="; ".join(reason for _, reason in findings),
    )


def math_segments(raw_content: str, *, is_formula: bool) -> list[str]:
    """The math parts of a block: $$...$$ and $...$ groups, or the whole
    block when it is a formula without dollar signs."""

    display = _DISPLAY.findall(raw_content)
    rest = _DISPLAY.sub(" ", raw_content)
    inline = _INLINE.findall(rest)
    segments = display + inline

    if not segments and is_formula:
        segments = [raw_content]

    return segments


def is_only_math(raw_content: str) -> bool:
    """Whether a text block is nothing but math (and item labels)."""

    text = raw_content.strip()

    if "$" in text:
        outside = _INLINE.sub(" ", _DISPLAY.sub(" ", text))
        outside = re.sub(r"\(?\b[A-Za-z0-9]{1,3}[).]", " ", outside)
        return not re.sub(r"[\s.,;:]", "", outside) and bool(
            math_segments(text, is_formula=False)
        )

    text = _ITEM_LABEL.sub("", text)

    if not re.fullmatch(r"[0-9A-Za-z\s+\-−×÷·=<>≤≥≠()\[\]^/.,⁰¹²³⁴⁵⁶⁷⁸⁹⁻⁺]+", text):
        return False

    # Any run of two or more letters is a word ("Solve", "pp"), not math.
    if re.search(r"[A-Za-z]{2,}", text):
        return False

    has_operation = re.search(
        r"[0-9A-Za-z)\]⁰¹²³⁴⁵⁶⁷⁸⁹]\s*[+\-−×÷·=<>≤≥≠/^]\s*[0-9A-Za-z(\[−-]", text
    )
    has_power = re.search(r"[⁰¹²³⁴⁵⁶⁷⁸⁹]", text)

    return bool(has_operation or has_power)


def _out_of_scope(raw_content: str) -> list[str]:
    commands = {
        name for name in _COMMAND.findall(raw_content) if name in OUT_OF_SCOPE_COMMANDS
    }
    symbols = {symbol for symbol in OUT_OF_SCOPE_SYMBOLS if symbol in raw_content}
    return sorted(f"\\{name}" for name in commands) + sorted(symbols)


def _linear(segment: str) -> str:
    # Rows first, so "\\ " is not read as the spacing command "\ ".
    text = _ROW_BREAK.sub("\n", segment)
    text = _TEXT_GROUP.sub("w", text)
    text = _ENVIRONMENT.sub(" ", text)
    text = text.replace(r"\{", "⦃").replace(r"\}", "⦄")
    text = _SPACING.sub(" ", text)

    for latex, symbol in _REPLACEMENTS:
        text = re.sub(re.escape(latex) + r"(?![A-Za-z])", symbol, text)

    return text


def _malformed(segment: str) -> list[str]:
    rows = []

    for row in _linear(segment).split("\n"):
        # Item labels such as "a)" or "12." are not part of the math.
        row = _ITEM_LABEL.sub("", re.sub(r"\s+", "", row.replace("&", "")))

        if row:
            rows.append(row)

    problems: list[str] = []

    if not _brackets_balanced("".join(rows)):
        problems.append("unbalanced brackets")

    for row in rows:
        # A row of an aligned block may start with "=" (a next step), so a
        # leading relation is not checked.
        for pattern, problem in _MALFORMED_PATTERNS:
            if pattern.search(row):
                problems.append(problem)

    return problems


def _brackets_balanced(text: str) -> bool:
    # Round and square brackets may pair with each other: interval notation
    # such as [2, 5) and (-∞, 3] is valid. LaTeX grouping braces are checked
    # on their own.
    depth = 0
    braces = 0
    sets = 0

    for character in text:
        if character in "([":
            depth += 1
        elif character in ")]":
            depth -= 1
            if depth < 0:
                return False
        elif character == "{":
            braces += 1
        elif character == "}":
            braces -= 1
            if braces < 0:
                return False
        elif character == "⦃":
            sets += 1
        elif character == "⦄":
            sets -= 1
            if sets < 0:
                return False

    return depth == 0 and braces == 0 and sets == 0
