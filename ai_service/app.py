# GUIDE: Starting point of the Python AI service (FastAPI). Receives the image, runs OCR, returns text + Braille.
# TAGALOG: Simula ng Python AI service. Tumatanggap ng larawan, nagpapatakbo ng OCR, nagbabalik ng text at Braille.

import logging
import os
import time
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Optional
from uuid import uuid4

from fastapi import (
    FastAPI,
    File,
    HTTPException,
    UploadFile,
    status,
)
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import Response

from services.ocr.official_api_client import HostedOcrError
from services.ocr.paddleocr_vl_service import PaddleOcrVlService
from services.ocr.source_store import is_valid_name as is_valid_source_name
from services.security.service_key import ServiceKeyMiddleware


logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO").upper(),
    format=(
        "%(asctime)s | %(levelname)s | "
        "%(name)s | %(message)s"
    ),
)

logger = logging.getLogger("tactilelens.ai")

BASE_DIR = Path(__file__).resolve().parent
UPLOAD_DIR = BASE_DIR / "uploads"

MAX_UPLOAD_BYTES = (
    int(os.getenv("MAX_UPLOAD_MB", "20"))
    * 1024
    * 1024
)

ALLOWED_IMAGE_TYPES = {
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/png": ".png",
    "image/webp": ".webp",
    "image/bmp": ".bmp",
    "image/tiff": ".tiff",
}

ALLOWED_IMAGE_EXTENSIONS = {
    ".jpg": ".jpg",
    ".jpeg": ".jpg",
    ".png": ".png",
    ".webp": ".webp",
    ".bmp": ".bmp",
    ".tif": ".tiff",
    ".tiff": ".tiff",
}


# Finds if the image is JPG/PNG/... by its first bytes (Inaalam kung JPG/PNG gamit ang unang bytes)
def detect_image_extension(image_bytes: bytes) -> Optional[str]:
    """Identify the real image type from the file's first bytes."""
    if image_bytes.startswith(b"\xff\xd8\xff"):
        return ".jpg"

    if image_bytes.startswith(b"\x89PNG\r\n\x1a\n"):
        return ".png"

    if (
        len(image_bytes) >= 12
        and image_bytes[:4] == b"RIFF"
        and image_bytes[8:12] == b"WEBP"
    ):
        return ".webp"

    if image_bytes.startswith(b"BM"):
        return ".bmp"

    if image_bytes.startswith((b"II*\x00", b"MM\x00*")):
        return ".tiff"

    return None


# Runs once on start (load OCR + Braille) and once on stop (Tumatakbo pag-start at pag-stop ng server)
@asynccontextmanager
async def lifespan(app: FastAPI):
    UPLOAD_DIR.mkdir(
        parents=True,
        exist_ok=True,
    )

    logger.info(
        "Loading PaddleOCR-VL service..."
    )

    app.state.ocr_service = await run_in_threadpool(
        PaddleOcrVlService
    )

    logger.info(
        "PaddleOCR-VL service is ready."
    )

    yield

    app.state.ocr_service = None


app = FastAPI(
    title="TactileLens AI Service",
    description=(
        "Document recognition using the full "
        "PaddleOCR-VL pipeline."
    ),
    version="1.0.0",
    lifespan=lifespan,
)

# Every route except /health needs X-Service-Key = AI_SERVICE_SECRET.
# Without the secret (local development) requests are not checked.
app.add_middleware(
    ServiceKeyMiddleware,
    secret=os.getenv("AI_SERVICE_SECRET"),
)


# GET /health: shows if the service is ready (Ipinapakita kung handa na ang service)
@app.get("/health")
async def health_check() -> dict:
    service: PaddleOcrVlService = (
        app.state.ocr_service
    )

    return {
        "success": True,
        "service": "TactileLens AI Service",
        "model": service.model_name,
        "device": service.device,
        "engine": service.engine,
        "ready": True,
    }


# GET /api/ocr-source/{name}: gives the saved image to the online OCR (Ibinibigay ang naka-save na larawan sa online OCR)
@app.get("/api/ocr-source/{name}")
async def ocr_source(name: str) -> Response:
    """An image waiting for Baidu to download it (hosted OCR by link).

    Behind the service key like every route: the backend relays Baidu's
    download. Unknown, finished and expired names all look the same.
    """

    service = getattr(app.state, "ocr_service", None)
    client = getattr(service, "_api_client", None)
    store = getattr(client, "source_store", None)

    image_bytes = (
        store.get(name)
        if store is not None and is_valid_source_name(name)
        else None
    )

    if image_bytes is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Not found.",
        )

    return Response(
        content=image_bytes,
        media_type="image/jpeg",
        headers={"Cache-Control": "no-store"},
    )


# POST /api/scan-document: main scan, image in -> blocks with text + Braille out (Pangunahing scan: larawan papasok, text at Braille palabas)
@app.post("/api/scan-document")
async def scan_document(
    image: UploadFile = File(...),
) -> dict:
    content_type = (
        image.content_type or ""
    ).lower()

    uploaded_filename = image.filename or ""

    uploaded_suffix = Path(
        uploaded_filename
    ).suffix.lower()

    declared_extension = ALLOWED_IMAGE_TYPES.get(
        content_type
    )

    if declared_extension is None:
        declared_extension = (
            ALLOWED_IMAGE_EXTENSIONS.get(
                uploaded_suffix
            )
        )

    if declared_extension is None:
        raise HTTPException(
            status_code=(
                status.HTTP_415_UNSUPPORTED_MEDIA_TYPE
            ),
            detail=(
                "Only JPG, JPEG, PNG, WEBP, BMP, "
                "and TIFF images are allowed."
            ),
        )

    logger.info(
        "Receiving image: filename=%s, content_type=%s",
        uploaded_filename,
        content_type or "not provided",
    )

    image_bytes = await image.read(
        MAX_UPLOAD_BYTES + 1
    )

    await image.close()

    if not image_bytes:
        raise HTTPException(
            status_code=(
                status.HTTP_400_BAD_REQUEST
            ),
            detail="The uploaded image is empty.",
        )

    if len(image_bytes) > MAX_UPLOAD_BYTES:
        maximum_size_mb = (
            MAX_UPLOAD_BYTES // (1024 * 1024)
        )

        raise HTTPException(
            status_code=(
                status.HTTP_413_REQUEST_ENTITY_TOO_LARGE
            ),
            detail=(
                "The image must not exceed "
                f"{maximum_size_mb} MB."
            ),
        )

    detected_extension = detect_image_extension(
        image_bytes
    )

    if detected_extension is None:
        raise HTTPException(
            status_code=(
                status.HTTP_415_UNSUPPORTED_MEDIA_TYPE
            ),
            detail="The uploaded file is not a valid image.",
        )

    temporary_path = (
        UPLOAD_DIR
        / f"{uuid4().hex}{detected_extension}"
    )

    started_at = time.perf_counter()

    try:
        temporary_path.write_bytes(image_bytes)

        service: PaddleOcrVlService = (
            app.state.ocr_service
        )

        result = await run_in_threadpool(
            service.scan_document,
            temporary_path,
        )

        result["processing_time_ms"] = round(
            (
                time.perf_counter()
                - started_at
            )
            * 1000,
            2,
        )

        return result

    except HostedOcrError as error:
        # Quota and outages: 503; failed job: 502; deadline: 504. The
        # message names the job and Baidu's code, never the token.
        logger.warning(
            "Hosted OCR request failed: %s",
            error,
        )

        raise HTTPException(
            status_code=error.status_code,
            detail={
                "code": error.code,
                "message": error.public_message,
            },
        ) from error

    except ValueError as error:
        logger.warning(
            "Invalid scan request: %s",
            error,
        )

        raise HTTPException(
            status_code=(
                status.HTTP_422_UNPROCESSABLE_ENTITY
            ),
            detail=str(error),
        ) from error

    except Exception as error:
        logger.exception(
            "PaddleOCR-VL document scan failed."
        )

        raise HTTPException(
            status_code=(
                status.HTTP_500_INTERNAL_SERVER_ERROR
            ),
            detail=(
                "The document could not be processed."
            ),
        ) from error

    finally:
        temporary_path.unlink(
            missing_ok=True
        )