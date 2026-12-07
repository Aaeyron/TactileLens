# GUIDE: Startup check that Liblouis and Braille tables are installed (used in Docker build).
# TAGALOG: Sinusuri kung naka-install ang Liblouis at Braille tables.

"""Checks that the installed Liblouis produces the Braille the app expects.

Run while the Docker image is built (see Dockerfile), so an image whose
lou_translate is missing, too old (Debian's liblouis-bin has no
--display-table) or uses different tables fails to build instead of
returning scans without Braille:

    python -m services.braille.runtime_check

The expected cells come from Liblouis 3.38.0, the version the AI service
is tested with and the app bundles (frontend/third_party/liblouis).
"""

import sys

from services.braille.braille_translation_service import (
    BrailleTranslationService,
)

# UEB Grade 2 (en-ueb-g2.ctb) and Nemeth (en-us-mathtext.ctb).
EXPECTED_TEXT = {
    "Multiply the polynomials.": "⠠⠍⠥⠇⠞⠊⠏⠇⠽⠀⠮⠀⠏⠕⠇⠽⠝⠕⠍⠊⠁⠇⠎⠲",
}
EXPECTED_FORMULAS = {
    "14x^3-31x^2+23x-12": "⠼⠂⠲⠰⠭⠸⠣⠼⠒⠤⠒⠂⠰⠭⠸⠣⠼⠆⠬⠼⠆⠒⠰⠭⠤⠼⠂⠆",
}


# Returns a list of what is missing (Listahan ng kulang)
def problems() -> list[str]:
    """Each mismatch or error, empty when Liblouis is right."""

    found = []

    try:
        service = BrailleTranslationService()
    except Exception as error:  # noqa: BLE001 - reported, not raised
        return [f"Liblouis could not be loaded: {error}"]

    checks = [
        (service.translate_text, source, expected)
        for source, expected in EXPECTED_TEXT.items()
    ] + [
        (service.translate_formula, source, expected)
        for source, expected in EXPECTED_FORMULAS.items()
    ]

    for translate, source, expected in checks:
        try:
            actual = translate(source)
        except Exception as error:  # noqa: BLE001 - reported, not raised
            found.append(f"{source!r}: {error}")
            continue

        if actual != expected:
            found.append(f"{source!r}: expected {expected}, got {actual!r}")

    return found


# Prints problems and exits with error if any (Nagpi-print ng problema at nag-e-error kung meron)
def main() -> int:
    found = problems()

    for problem in found:
        print(f"Liblouis check failed: {problem}", file=sys.stderr)

    if not found:
        print("Liblouis check passed.")

    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
