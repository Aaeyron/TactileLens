# GUIDE: Turns LaTeX math into simple text that the Braille translator (Liblouis) can read.
# TAGALOG: Ginagawang simpleng text ang LaTeX na math para mabasa ng Braille translator.

import re
from typing import Final


# Holds all the math clean-up rules (Lahat ng patakaran sa paglilinis ng math)
class BrailleMathNormalizer:
    """Convert PaddleOCR-VL LaTeX into linear math for Liblouis."""

    _fraction_command = re.compile(r"\\(?:dfrac|tfrac|frac)\b")

    _radical_command = re.compile(r"\\sqrt\b")

    _formatting_command = re.compile(
        r"\\(?:text|textrm|textbf|textit|mbox|mathrm|mathbf|mathit|operatorname)\b"
    )

    # \big( ... \Bigg] only size the delimiter, which is kept.
    _sized_delimiter = re.compile(r"\\(?:big|Big|bigg|Bigg)[lrm]?(?![A-Za-z])")

    _spacing_command = re.compile(r"\\q?quad(?![A-Za-z])")

    # ^{\prime}, ^{\prime\prime}, ^\prime and a bare \prime.
    _prime = re.compile(
        r"\^\s*\{((?:\s*\\prime)+)\s*\}" r"|\^\s*(\\prime)" r"|(\\prime)(?![A-Za-z])"
    )

    _row_break = re.compile(r"\\\\(?:\s*\[[^\]]*\])?")

    # Rows of supported environments become separate lines for Liblouis.
    # A private-use character survives the whitespace clean-up below.
    _row_separator: Final[str] = "\ue000"

    # Unicode superscripts (x², 10⁻³, xⁿ⁺¹), as OCR or text can write
    # them. Liblouis's Nemeth table has none of these characters, so each
    # run becomes ^{...} and is then handled like the caret form.
    _superscript_digits: Final[dict[str, str]] = {
        "⁰": "0",
        "¹": "1",
        "²": "2",
        "³": "3",
        "⁴": "4",
        "⁵": "5",
        "⁶": "6",
        "⁷": "7",
        "⁸": "8",
        "⁹": "9",
        "ⁿ": "n",
        "⁺": "+",
        "⁻": "-",
    }

    _superscript_run = re.compile("[⁰¹²³⁴⁵⁶⁷⁸⁹ⁿ⁺⁻]+")

    # Spaces or tabs around an operator. Liblouis's Nemeth table drops an
    # ASCII minus followed by a space ("x - 5" -> x 5), misreads "x != 5"
    # and doubles the spaces around "=" or "<". Spaces after an operator
    # always go; spaces before one only after an operand, so a sign that
    # starts a table cell ("x; -3") or a group keeps its place. Line breaks
    # (aligned rows) are never touched.
    _operator = r"(?:<=|>=|!=|~=|[+\-−=<>≤≥≠≈×÷·±∓*/])"
    _space_after_operator = re.compile(rf"({_operator})[ \t]+")
    _space_before_operator = re.compile(rf"(?<=[^\s;:,(\[{{])[ \t]+(?={_operator})")

    _grouped_exponent = re.compile(r"\^\s*\{\s*([^{}]+?)\s*\}")

    _grouped_subscript = re.compile(r"_\s*\{\s*([^{}]+?)\s*\}")

    _stacked_array_fraction = re.compile(
        r"\\left\s*\(\s*"
        r"\\begin\{array\}\{[^{}]*\}\s*"
        r"(.+?)\s*\\\\\s*(.+?)\s*"
        r"\\end\{array\}\s*"
        r"\\right\s*\)",
        re.DOTALL,
    )

    _stacked_double_slash_fraction = re.compile(
        r"\(\s*" r"([A-Za-z0-9.+\- ]+?)" r"\s*\\\\\s*" r"([A-Za-z0-9.+\- ]+?)" r"\s*\)"
    )

    # The backslash must not start a command: "(x\right)" is not a fraction.
    _stacked_single_slash_fraction = re.compile(
        r"\(\s*"
        r"([A-Za-z0-9.+\- ]+?)"
        r"\s*\\(?![A-Za-z])\s*"
        r"([A-Za-z0-9.+\- ]+?)"
        r"\s*\)"
    )

    _integer_exponent = re.compile(
        r"\^\s*(?:" r"\{\s*([+-]?\s*\d+)\s*\}" r"|" r"([+-]?\s*\d+)" r")"
    )

    _operator_replacements: Final[tuple[tuple[str, str], ...]] = (
        # Longer commands must appear before shorter prefixes.
        (r"\left", ""),
        (r"\right", ""),
        (r"\times", "×"),
        (r"\div", "÷"),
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
        (r"\sum", "∑"),
        (r"\prod", "∏"),
        (r"\int", "∫"),
        (r"\infty", "∞"),
        (r"\alpha", "α"),
        (r"\beta", "β"),
        (r"\gamma", "γ"),
        (r"\delta", "δ"),
        (r"\theta", "θ"),
        (r"\lambda", "λ"),
        (r"\mu", "μ"),
        (r"\pi", "π"),
        (r"\sigma", "σ"),
        (r"\%", "%"),
    )

    # Every LaTeX command this class converts. FormulaBrailleGuard holds
    # any formula using another command for review, because the final
    # clean-up below would turn it into a plain word ("\Big" -> "Big").
    SUPPORTED_COMMANDS: Final[frozenset[str]] = frozenset(
        {
            "frac",
            "dfrac",
            "tfrac",
            "sqrt",
            "text",
            "textrm",
            "textbf",
            "textit",
            "mbox",
            "mathrm",
            "mathbf",
            "mathit",
            "operatorname",
            "quad",
            "qquad",
            "prime",
        }
        | {
            f"{size}{side}"
            for size in ("big", "Big", "bigg", "Bigg")
            for side in ("", "l", "r", "m")
        }
        | {
            latex_command[1:]
            for latex_command, _ in _operator_replacements
            if latex_command[1:].isalpha()
        }
    )

    # Function names may stay as words; Liblouis reads them as written.
    FUNCTION_NAMES: Final[frozenset[str]] = frozenset(
        {
            "sin",
            "cos",
            "tan",
            "sec",
            "csc",
            "cot",
            "log",
            "ln",
            "exp",
            "lim",
            "max",
            "min",
        }
    )

    # Environments whose rows (\\) and columns (&) are linearised: each row
    # becomes one line. Stacked fractions written with "array" are handled
    # separately and are not listed here.
    SUPPORTED_ENVIRONMENTS: Final[frozenset[str]] = frozenset(
        {"aligned", "align", "align*", "gathered", "gather", "split"}
    )

    _line_environment = re.compile(
        r"\\begin\s*\{(aligned|align\*?|gathered|gather|split)\}"
        r"(.*?)"
        r"\\end\s*\{\1\}",
        re.DOTALL,
    )

    # Removes spaces around + - =, last step before Nemeth Braille (Tinatanggal ang espasyo sa + - =)
    @classmethod
    def tighten_operators(
        cls,
        content: str,
    ) -> str:
        """Remove spaces around operators; the last step before Nemeth."""

        tightened = cls._space_after_operator.sub(r"\1", content)

        return cls._space_before_operator.sub("", tightened)

    # Public version of the stacked-fraction step, used by the safety guard (Ginagamit ng guard)
    @classmethod
    def replace_stacked_fractions(
        cls,
        content: str,
    ) -> str:
        """Public form of the stacked-fraction step, for the review guard."""

        return cls._replace_stacked_fractions(content)

    # Main function: runs all the rules in order (Pangunahing function: pinapatakbo ang lahat ng rule)
    @classmethod
    def normalize(
        cls,
        content: str,
    ) -> str:
        """Return Liblouis-friendly linear mathematical content."""

        if not isinstance(content, str):
            return ""

        normalized = cls._remove_math_delimiters(content.strip())

        if not normalized:
            return ""

        normalized = cls._superscript_run.sub(
            cls._replace_superscript_run,
            normalized,
        )

        normalized = cls._replace_stacked_fractions(normalized)

        normalized = cls._sized_delimiter.sub("", normalized)

        normalized = cls._spacing_command.sub(" ", normalized)

        normalized = cls._prime.sub(cls._replace_primes, normalized)

        # After the commands above, so removing "&" cannot join a command
        # to the next word ("\quad&Add").
        normalized = cls._line_environment.sub(
            cls._linearise_rows,
            normalized,
        )

        normalized = cls._replace_fractions(normalized)

        normalized = cls._replace_radicals(normalized)

        normalized = cls._unwrap_formatting_commands(normalized)

        normalized = cls._integer_exponent.sub(
            cls._replace_integer_exponent,
            normalized,
        )

        normalized = cls._grouped_exponent.sub(
            cls._replace_grouped_exponent,
            normalized,
        )

        normalized = cls._grouped_subscript.sub(
            cls._replace_grouped_subscript,
            normalized,
        )

        for latex_command, symbol in cls._operator_replacements:
            normalized = normalized.replace(
                latex_command,
                symbol,
            )

        normalized = normalized.replace(
            "~",
            " ",
        )

        normalized = re.sub(
            r"\\[,;:!]",
            " ",
            normalized,
        )

        normalized = re.sub(
            r"\\(?:begin|end)\{[^{}]*\}",
            " ",
            normalized,
        )

        normalized = re.sub(
            r"\\([A-Za-z]+)\b",
            r"\1",
            normalized,
        )

        normalized = (
            normalized.replace("{", "(")
            .replace("}", ")")
            .replace(r"\\", " ")
            .replace("\\", " ")
        )

        normalized = re.sub(
            r"\s+",
            " ",
            normalized,
        )

        lines = (
            line.strip() for line in normalized.split(cls._row_separator)
        )

        return "\n".join(line for line in lines if line)

    # Puts multi-row math on one line (Ginagawang isang linya ang maraming hanay)
    @classmethod
    def _linearise_rows(
        cls,
        match: re.Match[str],
    ) -> str:
        """One line per row; alignment points (&) are removed.

        A space would become an extra blank Braille cell ("x+1 =4").
        """

        rows = cls._row_break.split(match.group(2))

        return cls._row_separator.join(
            re.sub(r"(?<!\\)&", "", row) for row in rows
        )

    # Changes \prime into the ′ mark (Ginagawang ′ ang \prime)
    @staticmethod
    def _replace_primes(
        match: re.Match[str],
    ) -> str:
        primes = match.group(1) or match.group(2) or match.group(3)

        return "′" * primes.count(r"\prime")

    # Changes \sqrt into readable one-line math (Ginagawang isang linya ang square root)
    @classmethod
    def _replace_radicals(
        cls,
        content: str,
    ) -> str:
        """Convert LaTeX radicals into readable linear math."""

        output: list[str] = []
        search_index = 0

        while True:
            match = cls._radical_command.search(
                content,
                search_index,
            )

            if match is None:
                output.append(content[search_index:])
                break

            output.append(content[search_index : match.start()])

            content_index = cls._skip_spaces(
                content,
                match.end(),
            )

            root_index = ""

            if content_index < len(content) and content[content_index] == "[":
                index_group = cls._read_bracketed_group(
                    content,
                    content_index,
                )

                if index_group is not None:
                    root_index, content_index = index_group
                    content_index = cls._skip_spaces(
                        content,
                        content_index,
                    )

            radicand = cls._read_braced_group(
                content,
                content_index,
            )

            if radicand is None:
                output.append(match.group(0))
                search_index = match.end()
                continue

            radicand_content, radicand_end = radicand

            linear_radicand = cls._replace_radicals(radicand_content)

            if root_index.strip():
                output.append(f"√[{root_index.strip()}]" f"({linear_radicand})")
            else:
                output.append(f"√({linear_radicand})")

            search_index = radicand_end

        return "".join(output)

    # Removes style commands like \mathrm, \textbf (Tinatanggal ang pang-style na command)
    @classmethod
    def _unwrap_formatting_commands(
        cls,
        content: str,
    ) -> str:
        """Remove visual LaTeX wrappers but preserve their text."""

        output: list[str] = []
        search_index = 0

        while True:
            match = cls._formatting_command.search(
                content,
                search_index,
            )

            if match is None:
                output.append(content[search_index:])
                break

            output.append(content[search_index : match.start()])

            group_start = cls._skip_spaces(
                content,
                match.end(),
            )

            group = cls._read_braced_group(
                content,
                group_start,
            )

            if group is None:
                output.append(match.group(0))
                search_index = match.end()
                continue

            group_content, group_end = group

            output.append(cls._unwrap_formatting_commands(group_content))

            search_index = group_end

        return "".join(output)

    # Handles x^{...} exponents (Para sa exponent na may braces)
    @staticmethod
    def _replace_grouped_exponent(
        match: re.Match[str],
    ) -> str:
        exponent = match.group(1).strip()

        if re.fullmatch(r"[A-Za-z0-9+-]+", exponent):
            return f"^{exponent}"

        return f"^({exponent})"

    # Handles x_{...} subscripts (Para sa subscript na may braces)
    @staticmethod
    def _replace_grouped_subscript(
        match: re.Match[str],
    ) -> str:
        subscript = match.group(1).strip()

        if re.fullmatch(r"[A-Za-z0-9+-]+", subscript):
            return f"_{subscript}"

        return f"_({subscript})"

    # Handles simple exponents like x^2 (Para sa simpleng exponent)
    @staticmethod
    def _replace_integer_exponent(
        match: re.Match[str],
    ) -> str:
        exponent = match.group(1) if match.group(1) is not None else match.group(2)

        normalized_exponent = exponent.replace(
            " ",
            "",
        )

        return f"^{normalized_exponent}"

    # Handles many exponents in a row (Para sa sunod-sunod na exponent)
    @classmethod
    def _replace_superscript_run(
        cls,
        match: re.Match[str],
    ) -> str:
        exponent = "".join(cls._superscript_digits[c] for c in match.group(0))

        return f"^{{{exponent}}}"

    # Helper for stacked fractions (Katulong sa fraction)
    @classmethod
    def _replace_stacked_fractions(
        cls,
        content: str,
    ) -> str:
        """Recover OCR fractions represented as stacked rows."""

        def replace_fraction(
            match: re.Match[str],
        ) -> str:
            numerator = match.group(1).replace("&", "").strip()

            denominator = match.group(2).replace("&", "").strip()

            if not numerator or not denominator:
                return match.group(0)

            return f"({numerator})/({denominator})"

        normalized = cls._stacked_array_fraction.sub(
            replace_fraction,
            content,
        )

        normalized = cls._stacked_double_slash_fraction.sub(
            replace_fraction,
            normalized,
        )

        normalized = cls._stacked_single_slash_fraction.sub(
            replace_fraction,
            normalized,
        )

        return normalized

    # Changes all \frac forms (Pinapalitan lahat ng \frac)
    @classmethod
    def _replace_fractions(
        cls,
        content: str,
    ) -> str:
        output: list[str] = []
        search_index = 0

        while True:
            match = cls._fraction_command.search(
                content,
                search_index,
            )

            if match is None:
                output.append(content[search_index:])
                break

            output.append(content[search_index : match.start()])

            numerator_start = cls._skip_spaces(
                content,
                match.end(),
            )

            numerator = cls._read_braced_group(
                content,
                numerator_start,
            )

            if numerator is None:
                output.append(match.group(0))
                search_index = match.end()
                continue

            numerator_content, numerator_end = numerator

            denominator_start = cls._skip_spaces(
                content,
                numerator_end,
            )

            denominator = cls._read_braced_group(
                content,
                denominator_start,
            )

            if denominator is None:
                output.append(content[match.start() : numerator_end])
                search_index = numerator_end
                continue

            denominator_content, denominator_end = denominator

            linear_numerator = cls._replace_fractions(numerator_content)

            linear_denominator = cls._replace_fractions(denominator_content)

            output.append(f"({linear_numerator})/" f"({linear_denominator})")

            search_index = denominator_end

        return "".join(output)

    # Moves past spaces (Nilalampasan ang espasyo)
    @staticmethod
    def _skip_spaces(
        content: str,
        start: int,
    ) -> int:
        index = start

        while index < len(content) and content[index].isspace():
            index += 1

        return index

    # Reads text inside { } (Binabasa ang laman ng { })
    @staticmethod
    def _read_braced_group(
        content: str,
        start: int,
    ) -> tuple[str, int] | None:
        if start >= len(content) or content[start] != "{":
            return None

        depth = 0

        for index in range(
            start,
            len(content),
        ):
            character = content[index]

            if character == "{":
                depth += 1
            elif character == "}":
                depth -= 1

                if depth == 0:
                    return (
                        content[start + 1 : index],
                        index + 1,
                    )

        return None

    # Reads text inside [ ] (Binabasa ang laman ng [ ])
    @staticmethod
    def _read_bracketed_group(
        content: str,
        start: int,
    ) -> tuple[str, int] | None:
        if start >= len(content) or content[start] != "[":
            return None

        depth = 0

        for index in range(start, len(content)):
            character = content[index]

            if character == "[":
                depth += 1
            elif character == "]":
                depth -= 1

                if depth == 0:
                    return (
                        content[start + 1 : index],
                        index + 1,
                    )

        return None

    # Removes $ ... $ and \( \) marks (Tinatanggal ang $ at \( \))
    @staticmethod
    def _remove_math_delimiters(
        content: str,
    ) -> str:
        normalized = content.strip()

        delimiters = (
            ("$$", "$$"),
            (r"\[", r"\]"),
            (r"\(", r"\)"),
            ("$", "$"),
        )

        for opening, closing in delimiters:
            if (
                normalized.startswith(opening)
                and normalized.endswith(closing)
                and len(normalized) >= len(opening) + len(closing)
            ):
                return normalized[len(opening) : -len(closing)].strip()

        return normalized
