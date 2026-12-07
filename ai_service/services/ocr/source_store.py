# GUIDE: Keeps scan images in memory for a short time so the online OCR can download them.
# TAGALOG: Itinatago sandali ang larawan para ma-download ng online OCR.

"""Images Baidu downloads by link instead of receiving them as an upload.

From Render's Singapore servers, uploading even a 90 KB image to Baidu can
take longer than a minute, so the hosted OCR job is submitted with a
``fileUrl`` and Baidu fetches the image from us. Each image is kept in
memory under a random, unguessable name only while its job runs (with a
time limit as a backstop) and is never written to disk.
"""

import secrets
import threading
import time
from typing import Callable, Optional

# 32 random bytes, URL-safe base64 without padding: 43 characters.
NAME_BYTES = 32
NAME_LENGTH = 43
NAME_SUFFIX = ".jpg"


# Checks the random file name format (Sinusuri ang anyo ng pangalan)
def is_valid_name(name: str) -> bool:
    """True for a name this store could have made (``<43 chars>.jpg``)."""

    if not name.endswith(NAME_SUFFIX):
        return False

    token = name[: -len(NAME_SUFFIX)]

    return len(token) == NAME_LENGTH and all(
        character.isascii() and (character.isalnum() or character in "-_")
        for character in token
    )


# The memory store (Imbakan sa memory)
class SourceImageStore:
    def __init__(
        self,
        *,
        ttl_seconds: float = 180.0,
        max_items: int = 20,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        self.ttl_seconds = ttl_seconds
        self.max_items = max_items
        self._clock = clock
        self._items: dict[str, tuple[bytes, float]] = {}
        self._lock = threading.Lock()

    # Saves an image, returns its random name (Sine-save at nagbibigay ng random na pangalan)
    def put(self, image_bytes: bytes) -> str:
        """Keeps a JPEG and returns its file name (``<token>.jpg``)."""

        name = secrets.token_urlsafe(NAME_BYTES) + NAME_SUFFIX

        with self._lock:
            self._drop_expired()

            # Bounded memory: the oldest image goes first.
            while len(self._items) >= self.max_items:
                oldest = min(self._items, key=lambda key: self._items[key][1])
                del self._items[oldest]

            self._items[name] = (image_bytes, self._clock() + self.ttl_seconds)

        return name

    # Gets an image by name (Kinukuha gamit ang pangalan)
    def get(self, name: str) -> Optional[bytes]:
        with self._lock:
            self._drop_expired()
            item = self._items.get(name)

        return item[0] if item else None

    # Removes an image (Tinatanggal)
    def discard(self, name: str) -> None:
        with self._lock:
            self._items.pop(name, None)

    # Number of saved images (Bilang ng larawan)
    def __len__(self) -> int:
        with self._lock:
            self._drop_expired()
            return len(self._items)

    # Removes old images (Tinatanggal ang luma)
    def _drop_expired(self) -> None:
        now = self._clock()

        for key in [key for key, (_, expires) in self._items.items() if expires <= now]:
            del self._items[key]
