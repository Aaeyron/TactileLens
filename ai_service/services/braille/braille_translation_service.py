# GUIDE: Changes text and math into Braille using the Liblouis program (lou_translate).
# TAGALOG: Ginagawang Braille ang text at math gamit ang Liblouis.

import os
import subprocess
from pathlib import Path
from typing import Final

from services.braille.braille_math_normalizer import BrailleMathNormalizer


# Error when Braille translation fails (Error kapag pumalya ang Braille)
class BrailleTranslationError(Exception):
    """Raised when Liblouis cannot translate recognized content."""


# Finds the lou_translate program (Hinahanap ang lou_translate na program)
def translator_executable(
    liblouis_root: Path,
    platform_name: str = os.name,
    configured_path: str | None = None,
) -> Path:
    """Path of the lou_translate program.

    LIBLOUIS_TRANSLATE (passed as configured_path) wins. Otherwise Windows
    uses the bundled bin/lou_translate.exe and Linux, for example the
    Docker image's Liblouis 3.38.0 with LIBLOUIS_ROOT=/opt/liblouis, uses
    bin/lou_translate.
    """

    if configured_path:
        return Path(configured_path).resolve()

    name = "lou_translate.exe" if platform_name == "nt" else "lou_translate"

    return liblouis_root / "bin" / name


# Main Braille translator (Pangunahing tagasalin sa Braille)
class BrailleTranslationService:
    """Translate normalized OCR content using Liblouis."""

    UEB_CODE: Final[str] = "ueb"
    NEMETH_CODE: Final[str] = "nemeth"

    _NEMETH_INPUT_REPLACEMENTS: Final[dict[str, str]] = {
        "≤": "<=",
        "≥": ">=",
        "≠": "!=",
        "≈": "~=",
    }

    # Reads settings (Braille tables) and checks Liblouis (Binabasa ang settings at sinusuri ang Liblouis)
    def __init__(
        self,
        liblouis_root: Path | None = None,
        timeout_seconds: float = 15.0,
    ) -> None:
        ai_service_directory = Path(__file__).resolve().parent.parent.parent

        configured_root = os.getenv("LIBLOUIS_ROOT")

        if liblouis_root is not None:
            self._liblouis_root = liblouis_root.resolve()
        elif configured_root:
            self._liblouis_root = Path(configured_root).resolve()
        else:
            self._liblouis_root = (
                ai_service_directory / "vendor" / "liblouis"
            ).resolve()

        self._executable = translator_executable(
            self._liblouis_root,
            configured_path=os.getenv("LIBLOUIS_TRANSLATE"),
        )

        configured_tables = os.getenv("LIBLOUIS_TABLES")

        if configured_tables:
            self._tables_directory = Path(configured_tables).resolve()
        else:
            self._tables_directory = (
                self._liblouis_root / "share" / "liblouis" / "tables"
            )

        self._display_table = self._tables_directory / "unicode.dis"

        self._ueb_table = self._tables_directory / "en-ueb-g2.ctb"

        # This table includes the Liblouis Nemeth definitions.
        self._nemeth_table = self._tables_directory / "en-us-mathtext.ctb"

        self._timeout_seconds = timeout_seconds

        self._validate_runtime()

    # True if Braille can be made (Totoo kung kaya nang gumawa ng Braille)
    @property
    def is_ready(self) -> bool:
        return True

    # Plain text -> Braille (Text papuntang Braille)
    def translate_text(
        self,
        content: str,
    ) -> str:
        """Translate English text into UEB Grade 2."""

        return self._translate(
            content=content,
            translation_table=self._ueb_table,
        )

    # Math -> Braille (Math papuntang Braille)
    def translate_formula(
        self,
        content: str,
    ) -> str:
        """Translate normalized mathematical content into Nemeth."""

        # Formulas and tables both pass here, whichever route they took.
        normalized_content = BrailleMathNormalizer.tighten_operators(content)

        for symbol, replacement in self._NEMETH_INPUT_REPLACEMENTS.items():
            normalized_content = normalized_content.replace(
                symbol,
                replacement,
            )

        return self._translate(
            content=normalized_content,
            translation_table=self._nemeth_table,
        )

    # Picks text or math translation for a block, applies safety checks (Pumipili kung text o math, may safety check)
    def translate_block(
        self,
        content: str,
        *,
        is_formula: bool,
        is_table: bool = False,
    ) -> dict[str, object]:
        normalized_content = content.strip()

        uses_nemeth = is_formula or is_table

        braille_code = self.NEMETH_CODE if uses_nemeth else self.UEB_CODE

        if not normalized_content:
            return {
                "success": True,
                "code": braille_code,
                "content": "",
                "error": None,
            }

        try:
            if uses_nemeth:
                braille_content = self.translate_formula(
                    normalized_content,
                )
            else:
                braille_content = self.translate_text(
                    normalized_content,
                )

            return {
                "success": True,
                "code": braille_code,
                "content": braille_content,
                "error": None,
            }

        except BrailleTranslationError as error:
            return {
                "success": False,
                "code": braille_code,
                "content": "",
                "error": str(error),
            }

        except Exception as error:
            print(
                "Unexpected Braille translation failure: "
                f"{type(error).__name__}: {error}"
            )

            return {
                "success": False,
                "code": braille_code,
                "content": "",
                "error": (
                    "Braille translation was unavailable for " "this document block."
                ),
            }

    # Runs lou_translate and reads the result (Pinapatakbo ang lou_translate at kinukuha ang resulta)
    def _translate(
        self,
        *,
        content: str,
        translation_table: Path,
    ) -> str:
        source_content = content.strip()

        if not source_content:
            return ""

        environment = os.environ.copy()

        environment["LOUIS_TABLEPATH"] = str(self._tables_directory)

        command = [
            str(self._executable),
            "--forward",
            "--display-table",
            str(self._display_table),
            str(translation_table),
        ]

        try:
            completed_process = subprocess.run(
                command,
                input=f"{source_content}\n",
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="strict",
                cwd=str(self._tables_directory),
                env=environment,
                timeout=self._timeout_seconds,
                check=False,
                creationflags=getattr(
                    subprocess,
                    "CREATE_NO_WINDOW",
                    0,
                ),
            )
        except subprocess.TimeoutExpired as error:
            raise BrailleTranslationError("Braille translation timed out.") from error
        except OSError as error:
            raise BrailleTranslationError("Liblouis could not be started.") from error
        except UnicodeError as error:
            raise BrailleTranslationError(
                "Liblouis returned invalid Unicode output."
            ) from error

        if completed_process.returncode != 0:
            error_message = completed_process.stderr.strip()

            raise BrailleTranslationError(
                error_message
                or (
                    "Liblouis translation failed with exit "
                    f"code {completed_process.returncode}."
                )
            )

        translated_content = completed_process.stdout.rstrip("\r\n")

        if not translated_content.strip():
            raise BrailleTranslationError(
                "Liblouis returned an empty Braille translation."
            )

        return translated_content

    # Checks Liblouis works on start (Sinusuri kung gumagana ang Liblouis)
    def _validate_runtime(self) -> None:
        required_paths = {
            "Liblouis translator": self._executable,
            "Unicode display table": self._display_table,
            "UEB Grade 2 table": self._ueb_table,
            "Nemeth math table": self._nemeth_table,
        }

        missing_files = [
            f"{label}: {path}"
            for label, path in required_paths.items()
            if not path.is_file()
        ]

        if missing_files:
            formatted_files = "\n".join(missing_files)

            raise FileNotFoundError(
                "The Liblouis runtime is incomplete. "
                "Missing required files:\n"
                f"{formatted_files}"
            )
