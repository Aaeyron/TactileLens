# GUIDE: Cleans OCR output (spaces, $ marks, peso sign, exponents) before showing it.
# TAGALOG: Nililinis ang resulta ng OCR bago ipakita.

import re

from services.ocr.latex_readable_converter import ensure_readable, latex_to_readable


# All clean-up rules for OCR text (Lahat ng patakaran sa paglilinis)
class OcrContentNormalizer:
    """Normalizes PaddleOCR-VL content for preview and translation."""

    FORMULA_BLOCK_TYPES = frozenset(
        {
            "formula",
            "display_formula",
            "inline_formula",
        }
    )

    # Unicode constants are used to avoid file-encoding corruption.
    PESO_SIGN = "\u20b1"
    CHECKED_BOX = "\u2611"
    BALLOT_BOX_WITH_X = "\u2612"

    # ============================================================
    # MATH DELIMITERS
    # ============================================================

    _opening_display_math = re.compile(r"^\s*\$\$\s*")

    _closing_display_math = re.compile(r"\s*\$\$\s*$")

    _opening_bracket_math = re.compile(r"^\s*\\\[\s*")

    _closing_bracket_math = re.compile(r"\s*\\\]\s*$")

    _opening_inline_math = re.compile(r"^\s*\\\(\s*")

    _closing_inline_math = re.compile(r"\s*\\\)\s*$")

    # ============================================================
    # PHILIPPINE PESO NORMALIZATION
    # ============================================================

    # PaddleOCR-VL may recognize the Philippine peso symbol
    # as an inline LaTeX lowercase or uppercase letter b.
    _misrecognized_peso = re.compile(
        r"\$\s*\\text\s*" r"\{\s*[bB]\s*\}\s*" r"\$\s*(?=\d)"
    )

    # PaddleOCR-VL may recognize the peso symbol as:
    #
    # P
    # Unicode checked box U+2611
    # Unicode ballot box with X U+2612
    #
    # These candidates are replaced only when currency context
    # is present and they appear before a number or x variable.
    _peso_symbol_candidate = re.compile(
        rf"(?<![\w{PESO_SIGN}])"
        rf"(?:P|{CHECKED_BOX}|{BALLOT_BOX_WITH_X})"
        r"[ \t]*(?=(?:\d|[xX]\b))"
    )

    _currency_context = re.compile(
        r"\b(?:"
        r"peso|pesos|money|price|prices|"
        r"cost|costs|costing|"
        r"buy|buys|buying|bought|"
        r"purchase|purchases|purchased|"
        r"pay|pays|paying|paid|"
        r"spend|spends|spending|spent|"
        r"cash|change|budget|wallet|"
        r"sale|worth|amount|"
        r"notebook|pen|item|items"
        r")\b",
        re.IGNORECASE,
    )

    # ============================================================
    # LATEX FORMATTING
    # ============================================================

    _latex_formatting_command = re.compile(
        r"\\(?:"
        r"text|mathrm|mathbf|boldsymbol|"
        r"mathit|mathsf|mathtt|operatorname"
        r")\s*\{([^{}]*)\}"
    )

    _latex_spacing_command = re.compile(r"\\[,;:!]")

    _escaped_space = re.compile(r"\\\s+")

    # Convert LaTeX integer exponents into Unicode superscripts.
    #
    # x^{2} becomes x²
    # x^{-2} becomes x⁻²
    # x^{+2} becomes x⁺²
    # x^{12} becomes x¹²
    #
    # Algebraic expressions such as x^{n + 1} remain unchanged.
    _integer_exponent = re.compile(
        r"\^\s*(?:" r"\{\s*([+-]?\s*\d+)\s*\}" r"|" r"([+-]?\s*\d+)" r")"
    )

    _superscript_translation = str.maketrans(
        {
            "0": "\u2070",
            "1": "\u00b9",
            "2": "\u00b2",
            "3": "\u00b3",
            "4": "\u2074",
            "5": "\u2075",
            "6": "\u2076",
            "7": "\u2077",
            "8": "\u2078",
            "9": "\u2079",
            "+": "\u207a",
            "-": "\u207b",
        }
    )

    # ============================================================
    # WHITESPACE
    # ============================================================

    _multiple_horizontal_spaces = re.compile(r"[ \t]+")

    _excessive_newlines = re.compile(r"\n{3,}")

    # ============================================================
    # PUBLIC NORMALIZATION
    # ============================================================

    # Main clean-up, picks formula or text rules (Pangunahing paglilinis)
    @classmethod
    def normalize(
        cls,
        content: str,
        block_type: str,
    ) -> str:
        """Return normalized content without changing the raw input."""

        if not isinstance(content, str):
            return ""

        normalized_type = (
            block_type.strip().lower() if isinstance(block_type, str) else ""
        )

        normalized_content = content.strip()

        if not normalized_content:
            return ""

        if normalized_type in cls.FORMULA_BLOCK_TYPES:
           result = cls._normalize_formula(normalized_content)
        else:
            result = cls._normalize_text(normalized_content)

        # Dollar signs are never meaningful in the readable output.
        return result.replace("$", "")

    # ============================================================
    # FORMULA NORMALIZATION
    # ============================================================

    # Clean-up for math (Paglilinis ng math)
    @classmethod
    def _normalize_formula(
        cls,
        content: str,
    ) -> str:
        normalized = cls._remove_outer_math_delimiters(content)

        # \text{...} and the other wrappers are left for latex_to_readable,
        # which keeps the spaces inside \text{}. Unwrapping them here put
        # the words in math mode, where spaces are dropped. Display only:
        # formula Braille is made from the raw content.
        normalized = cls._replace_spacing_commands(normalized)

        normalized = cls._replace_integer_exponents(normalized)

        # Convert any remaining LaTeX (roots, fractions, operators, ...).
        normalized = latex_to_readable(normalized)

        return cls._normalize_whitespace(normalized)

    # ============================================================
    # TEXT NORMALIZATION
    # ============================================================

    # Clean-up for normal text (Paglilinis ng text)
    @classmethod
    def _normalize_text(
        cls,
        content: str,
    ) -> str:
        normalized = cls._misrecognized_peso.sub(
            cls.PESO_SIGN,
            content,
        )

        # Convert inline or bare LaTeX in mixed text, such as $\sqrt{2}$.
        normalized = ensure_readable(normalized)

        normalized = cls._unwrap_formatting_commands(normalized)

        # Remove inline LaTeX dollar delimiters.
        #
        # "$5$" becomes "5"
        # "$x$" becomes "x"
        normalized = normalized.replace(
            "$",
            "",
        )

        normalized = cls._replace_spacing_commands(normalized)

        # PaddleOCR-VL may return handwritten formulas as text
        # blocks instead of formula blocks.

        normalized = cls._replace_integer_exponents(normalized)

        normalized = cls._normalize_whitespace(normalized)

        return cls._restore_contextual_peso_symbols(normalized)

    # Brings back the peso sign when the text is about money (Ibinabalik ang peso sign kapag tungkol sa pera)
    @classmethod
    def _restore_contextual_peso_symbols(
        cls,
        content: str,
    ) -> str:
        """Restore OCR peso candidates when the text indicates money."""

        if not cls._currency_context.search(content):
            return content

        return cls._peso_symbol_candidate.sub(
            cls.PESO_SIGN,
            content,
        )

    # ============================================================
    # MATH DELIMITER REMOVAL
    # ============================================================

    # Removes outer $ marks (Tinatanggal ang $ sa labas)
    @classmethod
    def _remove_outer_math_delimiters(
        cls,
        content: str,
    ) -> str:
        normalized = content

        normalized = cls._opening_display_math.sub(
            "",
            normalized,
            count=1,
        )

        normalized = cls._closing_display_math.sub(
            "",
            normalized,
            count=1,
        )

        normalized = cls._opening_bracket_math.sub(
            "",
            normalized,
            count=1,
        )

        normalized = cls._closing_bracket_math.sub(
            "",
            normalized,
            count=1,
        )

        normalized = cls._opening_inline_math.sub(
            "",
            normalized,
            count=1,
        )

        normalized = cls._closing_inline_math.sub(
            "",
            normalized,
            count=1,
        )

        return normalized.strip()

    # ============================================================
    # LATEX COMMAND CLEANUP
    # ============================================================

    # Removes style commands (Tinatanggal ang pang-style)
    @classmethod
    def _unwrap_formatting_commands(
        cls,
        content: str,
    ) -> str:
        normalized = content

        # Repeat because formatting commands can be nested.
        for _ in range(5):
            updated = cls._latex_formatting_command.sub(
                r"\1",
                normalized,
            )

            if updated == normalized:
                break

            normalized = updated

        return normalized

    # Changes \quad, \, into spaces (Ginagawang espasyo)
    @classmethod
    def _replace_spacing_commands(
        cls,
        content: str,
    ) -> str:
        normalized = cls._latex_spacing_command.sub(
            " ",
            content,
        )

        normalized = cls._escaped_space.sub(
            " ",
            normalized,
        )

        normalized = normalized.replace(
            "~",
            " ",
        )

        return normalized

    # Changes number exponents into small raised numbers like x² (Ginagawang maliit na numero sa taas)
    @classmethod
    def _replace_integer_exponents(
        cls,
        content: str,
    ) -> str:
        """Convert signed integer exponents to Unicode superscripts."""

        def replace_exponent(
            match: re.Match,
        ) -> str:
            exponent = match.group(1) if match.group(1) is not None else match.group(2)

            normalized_exponent = exponent.replace(
                " ",
                "",
            )

            return normalized_exponent.translate(cls._superscript_translation)

        return cls._integer_exponent.sub(
            replace_exponent,
            content,
        )

    # ============================================================
    # WHITESPACE NORMALIZATION
    # ============================================================

    # Removes double spaces (Tinatanggal ang dobleng espasyo)
    @classmethod
    def _normalize_whitespace(
        cls,
        content: str,
    ) -> str:
        normalized_lines = [
            cls._multiple_horizontal_spaces.sub(
                " ",
                line,
            ).strip()
            for line in content.splitlines()
        ]

        normalized = "\n".join(normalized_lines)

        normalized = cls._excessive_newlines.sub(
            "\n\n",
            normalized,
        )

        return normalized.strip()
