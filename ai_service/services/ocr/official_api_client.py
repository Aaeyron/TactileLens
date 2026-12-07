# GUIDE: Talks to the hosted PaddleOCR-VL API (Baidu): send image, wait, download results.
# TAGALOG: Kumakausap sa online PaddleOCR-VL (Baidu): magpadala, maghintay, mag-download ng resulta.

"""Client for PaddleOCR's official hosted API (Baidu AI Studio).

Used when PADDLEOCR_ENGINE=official_api. It sends one prepared image as an
asynchronous job, polls it, downloads the JSON Lines result and returns
only the page data the serializer reads (prunedResult with its block
fields). Everything else, including Baidu's image links, is dropped and
never stored, logged or returned.

Rules:
- The access token is a server-side secret from PADDLEOCR_ACCESS_TOKEN.
  It is only placed in the Authorization header; it is never logged,
  returned or included in an error.
- Within one copy of a job (see the last rule), an uploaded image is
  submitted at most once. A submit by link (about 200 bytes) that is stuck
  for 12 s is sent again on a new connection, up to 4 times, each counted
  as a page. Polling the same job again is not a resubmission.
- A daily page cap, kept below Baidu's 3,000 pages per day, stops
  submissions before Baidu's own limit is reached.
- With a public base URL (PADDLEOCR_SOURCE_BASE_URL, or Render's
  RENDER_EXTERNAL_URL), the image is not uploaded: the job is submitted
  with a fileUrl and Baidu downloads the image from that link, which stays
  valid only while the job runs. PADDLEOCR_SUBMIT_MODE=upload turns this
  off.

- Status checks and result downloads reuse a kept-open connection
  (KeepAliveTransport); submits use a new connection each time.
- A job that has not come back after PADDLEOCR_HEDGE_AFTER_SECONDS (15 s
  on Render) gets a second copy of the same request, and after another
  15 s a third (PADDLEOCR_MAX_JOBS, at most 3 in all). The first copy to
  finish is used and the others are stopped. A copy that fails with an
  outage or a stall is replaced the same way. Each copy is counted as a
  page. Same model and same image, so the reading does not change.

Uses only the standard library.
"""

import http.client
import json
import logging
import os
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from concurrent.futures import FIRST_COMPLETED, Future, ThreadPoolExecutor, wait
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Callable, Optional

from services.ocr.source_store import SourceImageStore

logger = logging.getLogger("tactilelens.ai")

DEFAULT_JOB_URL = "https://paddleocr.aistudio-app.com/api/v2/ocr/jobs"
DEFAULT_MODEL = "PaddleOCR-VL-1.6"
DEFAULT_AUTH_SCHEME = "bearer"

# Provisional until the remaining timing runs; see the Phase 2 plan.
DEFAULT_DEADLINE_SECONDS = 150.0
# How often a running job is checked. Each check is a small request; a
# shorter wait returns a finished page sooner (set per deployment with
# PADDLEOCR_API_POLL_SECONDS).
DEFAULT_POLL_SECONDS = 1.0
# One HTTP request to Baidu (submit, one poll, the result download). Render's
# Singapore servers can take longer than 30 s to submit a small image, so it
# is set per deployment (PADDLEOCR_API_REQUEST_TIMEOUT_SECONDS); a request
# never runs past the overall deadline.
DEFAULT_REQUEST_TIMEOUT_SECONDS = 30.0

# Where the backend serves images for Baidu to download (see source_store).
SOURCE_PATH = "/api/ocr-source"
SUBMIT_BY_LINK = "link"
SUBMIT_BY_UPLOAD = "upload"

# The route from Render (Singapore) to Baidu (Beijing) sometimes stalls a
# connection for good. Small requests normally answer in 1-2 s, so they are
# cut short and tried again on a new connection while the deadline allows:
# a submit by link up to 4 times (see _submit), each status check after
# 10 s, and the result download up to 3 times.
DEFAULT_SUBMIT_TIMEOUT_SECONDS = 12.0
SUBMIT_BY_LINK_ATTEMPTS = 4
DEFAULT_POLL_TIMEOUT_SECONDS = 10.0
DOWNLOAD_TIMEOUT_SECONDS = 30.0

# A normal job is back in 5-15 s; some sit for a minute or more on the
# route to Beijing. After this long a second copy is sent and the first to
# finish wins (0 turns it off). At most MAX_JOBS copies per scan, and a new
# copy only while enough of the deadline is left for it to finish.
DEFAULT_HEDGE_AFTER_SECONDS = 15.0
DEFAULT_MAX_JOBS = 3
MAX_JOBS_LIMIT = 3
HEDGE_MIN_SECONDS_LEFT = 20.0
DOWNLOAD_ATTEMPTS = 3

BAIDU_DAILY_PAGE_LIMIT = 3000
DEFAULT_DAILY_PAGE_CAP = 2500

# Baidu counts days in China Standard Time (UTC+8), as does the
# Philippines.
QUOTA_TIMEZONE = timezone(timedelta(hours=8))

# Same options as the official async sample; layout detection is on by
# default, orientation correction and unwarping are off as in the local
# engine.
OPTIONAL_PAYLOAD = {
    "useDocOrientationClassify": False,
    "useDocUnwarping": False,
    "useChartRecognition": False,
}

PAGE_FIELDS = ("width", "height", "page_index")
BLOCK_FIELDS = (
    "block_label",
    "block_content",
    "block_bbox",
    "block_polygon_points",
    "block_id",
    "block_order",
)

# Baidu error codes (async API guide and quota page).
QUOTA_CODES = frozenset({12001, 12002})
UNAVAILABLE_CODES = frozenset({10010})
JOB_GONE_CODES = frozenset({11001, 11002, 11003})


# ==========================
# Errors
# ==========================


# Base error for the online OCR (Pangunahing error ng online OCR)
class HostedOcrError(Exception):
    """Base error. status_code and code are what the AI service returns."""

    status_code = 502
    code = "hosted_ocr_error"
    public_message = "The online OCR service could not process the image."


# Daily limit reached (Naabot ang limit ngayong araw)
class HostedOcrQuotaExceeded(HostedOcrError):
    status_code = 503
    code = "hosted_ocr_quota"
    public_message = "The online OCR limit for today has been reached."


# Service cannot be reached (Hindi maabot ang service)
class HostedOcrUnavailable(HostedOcrError):
    status_code = 503
    code = "hosted_ocr_unavailable"
    public_message = "The online OCR service is unavailable."


# The OCR job failed (Pumalya ang OCR job)
class HostedOcrJobFailed(HostedOcrError):
    status_code = 502
    code = "hosted_ocr_failed"
    public_message = "The online OCR service could not read the image."


# Internal: job copy was stopped (Itinigil ang kopya ng job)
class _Cancelled(Exception):
    """Another copy of the job already finished; this one stops."""


# Took too long (Sobrang tagal)
class HostedOcrTimeout(HostedOcrError):
    status_code = 504
    code = "hosted_ocr_timeout"
    public_message = "The online OCR service took too long."


# ==========================
# HTTP
# ==========================


# Simple HTTP reply holder (Lalagyan ng HTTP na sagot)
@dataclass(frozen=True)
class HttpResponse:
    status: int
    body: bytes

    def json(self) -> Any:
        try:
            return json.loads(self.body.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            return None


# Network error (Error sa network)
class TransportError(Exception):
    """No HTTP response at all (DNS, connection, timeout)."""


Transport = Callable[[str, str, dict[str, str], bytes | None, float], HttpResponse]


# Plain HTTP request using urllib (Simpleng HTTP request)
def urllib_transport(
    method: str,
    url: str,
    headers: dict[str, str],
    body: bytes | None,
    timeout: float,
) -> HttpResponse:
    request = urllib.request.Request(url, data=body, headers=headers, method=method)

    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            return HttpResponse(response.status, response.read())
    except urllib.error.HTTPError as error:
        return HttpResponse(error.code, error.read())
    except (urllib.error.URLError, TimeoutError, OSError) as error:
        # The message names the host and the reason, never the headers.
        raise TransportError(type(error).__name__) from None


# Reuses connections so requests are faster (Inuulit ang koneksyon para mas mabilis)
class KeepAliveTransport:
    """A transport that keeps connections to Baidu open between requests.

    urllib opens a new connection for every request: to Baidu that costs
    about 1.1-2 s (TCP + TLS) before the request is even sent, and every
    new connection is another chance to stall on the long route. A job
    makes one status check a second, so most of a scan's wait was spent
    opening connections. Measured from the Philippines (2026-12-03, GET to
    the job URL): 1.44-2.25 s per request on new connections, 0.36 s on
    one kept-open connection.

    - GET requests (status checks, the result download) reuse an idle
      connection to the same host, kept at most IDLE_SECONDS.
    - POST requests (job submits) always use a new connection and close it,
      as before: a submit that is sent again goes out on a new connection.
    - Any error closes that connection and raises TransportError, so the
      client's own retries start on a new connection; it is never retried
      here.
    - Thread safe: each request has a connection to itself.
    """

    IDLE_SECONDS = 15.0
    MAX_IDLE_PER_HOST = 4

    def __init__(self, clock: Callable[[], float] = time.monotonic) -> None:
        self._clock = clock
        self._lock = threading.Lock()
        self._idle: dict[tuple[str, str, int], list[tuple[Any, float]]] = {}
        self._user_agent = f"Python-urllib/{sys.version_info[0]}.{sys.version_info[1]}"

    def __call__(
        self,
        method: str,
        url: str,
        headers: dict[str, str],
        body: bytes | None,
        timeout: float,
    ) -> HttpResponse:
        parts = urllib.parse.urlsplit(url)
        scheme = parts.scheme.lower()

        if scheme not in ("http", "https") or not parts.hostname:
            raise TransportError("UnsupportedURL")

        key = (scheme, parts.hostname, parts.port or (443 if scheme == "https" else 80))
        target = urllib.parse.urlunsplit(("", "", parts.path or "/", parts.query, ""))
        keep = method.upper() == "GET"
        connection = self._take(key) if keep else None

        if connection is None:
            connection_class = (
                http.client.HTTPSConnection if scheme == "https" else http.client.HTTPConnection
            )
            connection = connection_class(key[1], key[2], timeout=timeout)

        try:
            connection.timeout = timeout
            if connection.sock is not None:
                connection.sock.settimeout(timeout)

            sent_headers = {"User-Agent": self._user_agent, **headers}
            if not keep:
                sent_headers["Connection"] = "close"

            connection.request(method, target, body=body, headers=sent_headers)
            response = connection.getresponse()
            data = response.read()
        except (http.client.HTTPException, OSError) as error:
            connection.close()
            # The message names the reason, never the headers.
            raise TransportError(type(error).__name__) from None

        if keep and not response.will_close:
            self._give_back(key, connection)
        else:
            connection.close()

        return HttpResponse(response.status, data)

    # Takes a saved connection (Kumukuha ng naka-save na koneksyon)
    def _take(self, key: tuple[str, str, int]) -> Any:
        now = self._clock()

        with self._lock:
            idle = self._idle.get(key, [])

            while idle:
                connection, since = idle.pop()
                if now - since <= self.IDLE_SECONDS:
                    return connection
                connection.close()

        return None

    # Returns a connection for reuse (Ibinabalik ang koneksyon)
    def _give_back(self, key: tuple[str, str, int], connection: Any) -> None:
        with self._lock:
            idle = self._idle.setdefault(key, [])

            if len(idle) < self.MAX_IDLE_PER_HOST:
                idle.append((connection, self._clock()))
                return

        connection.close()

    # Closes all connections (Isinasara lahat ng koneksyon)
    def close(self) -> None:
        with self._lock:
            idle, self._idle = self._idle, {}

        for connections in idle.values():
            for connection, _ in connections:
                connection.close()


# ==========================
# Daily page cap
# ==========================


# Counts pages per day to protect the free limit (Bilang ng page kada araw)
class DailyPageCounter:
    """Pages submitted today, shared by every request in this process.

    With PADDLEOCR_PAGE_COUNT_FILE set, the count survives restarts.
    Each process keeps its own count, so run one AI service instance.
    """

    def __init__(
        self,
        daily_cap: int,
        state_file: Path | None = None,
        today: Callable[[], str] | None = None,
    ) -> None:
        if not 0 < daily_cap < BAIDU_DAILY_PAGE_LIMIT:
            raise ValueError(
                "PADDLEOCR_DAILY_PAGE_CAP must be between 1 and "
                f"{BAIDU_DAILY_PAGE_LIMIT - 1}."
            )

        self.daily_cap = daily_cap
        self._state_file = state_file
        self._today = today or (
            lambda: datetime.now(QUOTA_TIMEZONE).date().isoformat()
        )
        self._lock = threading.Lock()
        self._day, self._pages = self._load()

    # Adds pages, errors if over the limit (Nagdadagdag, error kapag lampas)
    def reserve(self, pages: int = 1) -> int:
        """Count pages before submitting. Raises when the cap is reached."""

        with self._lock:
            self._roll_over()

            if self._pages + pages > self.daily_cap:
                raise HostedOcrQuotaExceeded(
                    f"Daily page cap of {self.daily_cap} reached."
                )

            self._pages += pages
            self._save()

            return self._pages

    # Pages used today (Page na nagamit ngayon)
    @property
    def pages_today(self) -> int:
        with self._lock:
            self._roll_over()
            return self._pages

    # Resets the count on a new day (Nire-reset pag bagong araw)
    def _roll_over(self) -> None:
        today = self._today()

        if today != self._day:
            self._day, self._pages = today, 0

    # Reads the count from file (Binabasa ang bilang sa file)
    def _load(self) -> tuple[str, int]:
        today = self._today()

        if self._state_file is None or not self._state_file.is_file():
            return today, 0

        try:
            state = json.loads(self._state_file.read_text(encoding="utf-8"))
            day, pages = str(state["day"]), int(state["pages"])
        except (OSError, ValueError, KeyError, TypeError):
            logger.warning("Page counter file unreadable; starting from 0.")
            return today, 0

        return (day, pages) if day == today else (today, 0)

    # Saves the count to file (Sine-save ang bilang)
    def _save(self) -> None:
        if self._state_file is None:
            return

        try:
            self._state_file.write_text(
                json.dumps({"day": self._day, "pages": self._pages}),
                encoding="utf-8",
            )
        except OSError:
            logger.warning("Could not save the page counter file.")


# ==========================
# Client
# ==========================


# Main client for the online OCR (Pangunahing client ng online OCR)
class OfficialApiClient:
    def __init__(
        self,
        *,
        token: str,
        page_counter: DailyPageCounter,
        job_url: str = DEFAULT_JOB_URL,
        model: str = DEFAULT_MODEL,
        auth_scheme: str = DEFAULT_AUTH_SCHEME,
        deadline_seconds: float = DEFAULT_DEADLINE_SECONDS,
        poll_seconds: float = DEFAULT_POLL_SECONDS,
        request_timeout_seconds: float = DEFAULT_REQUEST_TIMEOUT_SECONDS,
        submit_timeout_seconds: float = DEFAULT_SUBMIT_TIMEOUT_SECONDS,
        poll_timeout_seconds: float = DEFAULT_POLL_TIMEOUT_SECONDS,
        source_base_url: str = "",
        source_store: Optional[SourceImageStore] = None,
        transport: Transport = urllib_transport,
        clock: Callable[[], float] = time.monotonic,
        sleep: Callable[[float], None] = time.sleep,
        hedge_after_seconds: float = 0.0,
        max_jobs: int = 1,
    ) -> None:
        if not token:
            raise ValueError("PADDLEOCR_ACCESS_TOKEN is not set.")

        self._token = token
        self.page_counter = page_counter
        self.job_url = job_url
        self.model = model
        self.auth_scheme = auth_scheme
        self.deadline_seconds = deadline_seconds
        self.poll_seconds = poll_seconds
        self.request_timeout_seconds = request_timeout_seconds
        self.submit_timeout_seconds = submit_timeout_seconds
        self.poll_timeout_seconds = poll_timeout_seconds
        # Submit by link when a public base URL is known; else upload.
        self.source_base_url = source_base_url.rstrip("/")
        self.source_store = source_store or SourceImageStore(
            ttl_seconds=deadline_seconds + 30.0
        )
        self._transport = transport
        self._clock = clock
        self._sleep = sleep
        self.hedge_after_seconds = max(0.0, hedge_after_seconds)
        self.max_jobs = max(1, min(MAX_JOBS_LIMIT, max_jobs))

    def __repr__(self) -> str:
        # Never show the token.
        return f"OfficialApiClient(model={self.model!r}, job_url={self.job_url!r})"

    # Builds the client from .env settings (Ginagawa mula sa .env)
    @classmethod
    def from_environment(cls) -> "OfficialApiClient":
        state_file = os.getenv("PADDLEOCR_PAGE_COUNT_FILE", "").strip()

        return cls(
            token=os.getenv("PADDLEOCR_ACCESS_TOKEN", "").strip(),
            page_counter=DailyPageCounter(
                daily_cap=int(
                    os.getenv("PADDLEOCR_DAILY_PAGE_CAP", str(DEFAULT_DAILY_PAGE_CAP))
                ),
                state_file=Path(state_file) if state_file else None,
            ),
            job_url=os.getenv("PADDLEOCR_API_URL", DEFAULT_JOB_URL),
            model=os.getenv("PADDLEOCR_API_MODEL", DEFAULT_MODEL),
            auth_scheme=os.getenv("PADDLEOCR_API_AUTH_SCHEME", DEFAULT_AUTH_SCHEME),
            deadline_seconds=float(
                os.getenv(
                    "PADDLEOCR_API_DEADLINE_SECONDS", str(DEFAULT_DEADLINE_SECONDS)
                )
            ),
            request_timeout_seconds=float(
                os.getenv(
                    "PADDLEOCR_API_REQUEST_TIMEOUT_SECONDS",
                    str(DEFAULT_REQUEST_TIMEOUT_SECONDS),
                )
            ),
            poll_seconds=max(
                0.5,
                float(
                    os.getenv("PADDLEOCR_API_POLL_SECONDS", str(DEFAULT_POLL_SECONDS))
                ),
            ),
            source_base_url=_source_base_url_from_environment(),
            transport=KeepAliveTransport(),
            hedge_after_seconds=float(
                os.getenv(
                    "PADDLEOCR_HEDGE_AFTER_SECONDS", str(DEFAULT_HEDGE_AFTER_SECONDS)
                )
            ),
            max_jobs=int(os.getenv("PADDLEOCR_MAX_JOBS", str(DEFAULT_MAX_JOBS))),
        )

    # True if Baidu downloads the image by link (Totoo kung link ang gamit)
    @property
    def submits_by_link(self) -> bool:
        return bool(self.source_base_url)

    # Main: image in -> OCR pages out (Larawan papasok, resulta palabas)
    def parse_document(self, image_bytes: bytes, file_name: str) -> list[dict[str, Any]]:
        """Run one image through the hosted pipeline. Returns page dicts
        shaped like the local engine's result JSON."""

        started = self._clock()
        self.page_counter.reserve(1)

        # The link stays valid only while this job runs.
        source_name = (
            self.source_store.put(image_bytes) if self.submits_by_link else None
        )

        try:
            if self.hedge_after_seconds > 0 and self.max_jobs > 1:
                job_id, pages, copy = self._run_copies(
                    image_bytes, file_name, started, source_name
                )
            else:
                job_id, pages = self._run_job(
                    image_bytes, file_name, started, source_name, None
                )
                copy = 1
        finally:
            if source_name:
                self.source_store.discard(source_name)

        logger.info(
            "Hosted OCR job %s finished in %.1f s (copy %d, %d page(s), "
            "%d of %d pages today).",
            job_id,
            self._clock() - started,
            copy,
            len(pages),
            self.page_counter.pages_today,
            self.page_counter.daily_cap,
        )

        return pages

    # Runs one job from submit to download (Isang job mula submit hanggang download)
    def _run_job(
        self,
        image_bytes: bytes,
        file_name: str,
        started: float,
        source_name: Optional[str],
        cancel: Optional[threading.Event],
    ) -> tuple[str, list[dict[str, Any]]]:
        """Submit, poll and download one job."""

        job_id = self._submit(image_bytes, file_name, started, source_name, cancel)
        logger.info(
            "Hosted OCR job %s submitted in %.1f s (%d bytes, by %s).",
            job_id,
            self._clock() - started,
            len(image_bytes),
            SUBMIT_BY_LINK if source_name else SUBMIT_BY_UPLOAD,
        )
        json_url = self._wait_for_result(job_id, started, cancel)
        _stop_if_cancelled(cancel)
        return job_id, self._download_pages(job_id, json_url, started)

    # Starts a 2nd copy if the 1st is slow, uses the first to finish (Nagsisimula ng kopya kapag mabagal)
    def _run_copies(
        self,
        image_bytes: bytes,
        file_name: str,
        started: float,
        source_name: Optional[str],
    ) -> tuple[str, list[dict[str, Any]], int]:
        """Run the job, adding a copy each time hedge_after_seconds pass
        without an answer or a copy fails with an outage or a stall. The
        first copy to finish wins; the others are told to stop."""

        cancel = threading.Event()
        pool = ThreadPoolExecutor(
            max_workers=self.max_jobs, thread_name_prefix="hosted-ocr"
        )
        copies: dict[Future, int] = {}
        first_error: Optional[HostedOcrError] = None
        cap_reached = False
        checked: set[Future] = set()

        def launch() -> None:
            number = len(copies) + 1
            copies[
                pool.submit(
                    self._run_job, image_bytes, file_name, started, source_name, cancel
                )
            ] = number

        try:
            launch()  # The first page is already counted.
            next_copy_at = time.monotonic() + self.hedge_after_seconds

            while True:
                left = self.deadline_seconds - (self._clock() - started)
                can_add = (
                    not cap_reached
                    and len(copies) < self.max_jobs
                    and left > HEDGE_MIN_SECONDS_LEFT
                )
                # Copies not yet looked at, including any that just finished.
                pending = [future for future in copies if future not in checked]
                running = [future for future in pending if not future.done()]

                if running and len(running) == len(pending):
                    wait(
                        running,
                        timeout=max(0.0, next_copy_at - time.monotonic())
                        if can_add
                        else None,
                        return_when=FIRST_COMPLETED,
                    )

                for future in [f for f in copies if f.done() and f not in checked]:
                    checked.add(future)
                    try:
                        job_id, pages = future.result()
                    except (HostedOcrUnavailable, HostedOcrTimeout) as error:
                        # Worth another copy while time is left.
                        first_error = first_error or error
                        continue

                    return job_id, pages, copies[future]

                pending = [future for future in copies if future not in checked]
                left = self.deadline_seconds - (self._clock() - started)
                can_add = (
                    not cap_reached
                    and len(copies) < self.max_jobs
                    and left > HEDGE_MIN_SECONDS_LEFT
                )

                if can_add and (not pending or time.monotonic() >= next_copy_at):
                    try:
                        self.page_counter.reserve(1)
                    except HostedOcrQuotaExceeded as error:
                        if not pending:
                            raise first_error or error
                        cap_reached = True
                        continue

                    logger.warning(
                        "Hosted OCR %s after %.1f s; sending copy %d of %d.",
                        "copy failed" if not pending else "job not back",
                        self._clock() - started,
                        len(copies) + 1,
                        self.max_jobs,
                    )
                    launch()
                    next_copy_at = time.monotonic() + self.hedge_after_seconds
                elif not pending:
                    assert first_error is not None
                    raise first_error
        finally:
            cancel.set()
            pool.shutdown(wait=False)

    # ---------- submit ----------

    # Time left before giving up (Natitirang oras)
    def _timeout(self, started: float) -> float:
        """The request timeout, cut so a request ends by the overall deadline."""
        left = self.deadline_seconds - (self._clock() - started)
        return max(1.0, min(self.request_timeout_seconds, left))

    # Sends the job (Ipinapadala ang job)
    def _submit(
        self,
        image_bytes: bytes,
        file_name: str,
        started: float,
        source_name: Optional[str] = None,
        cancel: Optional[threading.Event] = None,
    ) -> str:
        if source_name:
            # Baidu downloads the image itself (JSON body, as the official
            # sample's URL mode).
            body = json.dumps(
                {
                    "fileUrl": f"{self.source_base_url}/{source_name}",
                    "model": self.model,
                    "optionalPayload": OPTIONAL_PAYLOAD,
                }
            ).encode("utf-8")
            content_type = "application/json"
        else:
            body, content_type = _multipart(
                {"model": self.model, "optionalPayload": json.dumps(OPTIONAL_PAYLOAD)},
                file_name,
                image_bytes,
            )

        headers = self._headers()
        headers["Content-Type"] = content_type

        # A submit by link is about 200 bytes and normally answers in 1-2 s;
        # a longer wait means the connection is stuck, so it is cut short and
        # sent once more on a new connection. If the first one did reach
        # Baidu, the cost is one extra page on the daily count. An upload is
        # never resent.
        attempts = SUBMIT_BY_LINK_ATTEMPTS if source_name else 1
        response = None

        for attempt in range(1, attempts + 1):
            _stop_if_cancelled(cancel)
            timeout = self._timeout(started)

            if source_name:
                timeout = min(timeout, self.submit_timeout_seconds)

            try:
                response = self._transport("POST", self.job_url, headers, body, timeout)
                break
            except TransportError as error:
                elapsed = self._clock() - started
                left = self.deadline_seconds - elapsed

                if attempt < attempts and left > self.submit_timeout_seconds:
                    logger.warning(
                        "Submit by link stuck (%s) after %.1f s; sending it again.",
                        error,
                        elapsed,
                    )
                    self.page_counter.reserve(1)
                    continue

                raise HostedOcrUnavailable(
                    f"Submit failed ({error}) after {elapsed:.1f} s "
                    f"({len(image_bytes)} bytes, {attempt} attempt(s))."
                ) from None

        payload = response.json()

        if not isinstance(payload, dict):
            payload = {}

        job_id = (payload.get("data") or {}).get("jobId")

        if response.status == 200 and payload.get("code") == 0 and job_id:
            return str(job_id)

        raise _error_for(response.status, payload, "submit")

    # ---------- poll ----------

    # Checks job status until done (Tinitingnan hanggang tapos)
    def _wait_for_result(
        self, job_id: str, started: float, cancel: Optional[threading.Event] = None
    ) -> str:
        url = f"{self.job_url}/{urllib.parse.quote(job_id, safe='')}"

        while True:
            _stop_if_cancelled(cancel)

            if self._clock() - started > self.deadline_seconds:
                raise HostedOcrTimeout(
                    f"Job {job_id} not finished after {self.deadline_seconds:.0f} s."
                )

            try:
                response = self._transport(
                    "GET",
                    url,
                    self._headers(),
                    None,
                    min(self._timeout(started), self.poll_timeout_seconds),
                )
            except TransportError:
                # Asking about the same job again is safe; keep polling.
                self._sleep(self.poll_seconds)
                continue

            payload = response.json()

            if not isinstance(payload, dict):
                payload = {}

            if response.status != 200 or payload.get("code") != 0:
                raise _error_for(response.status, payload, f"job {job_id}")

            data = payload.get("data") or {}
            state = data.get("state")

            if state == "done":
                json_url = (data.get("resultUrl") or {}).get("jsonUrl")

                if not json_url:
                    raise HostedOcrJobFailed(f"Job {job_id} finished without a result.")

                return json_url

            if state == "failed":
                raise HostedOcrJobFailed(
                    f"Job {job_id} failed: {data.get('errorMsg') or 'no reason given'}"
                )

            self._sleep(self.poll_seconds)

    # ---------- result ----------

    # Downloads the result file (Dina-download ang resulta)
    def _download_pages(
        self, job_id: str, json_url: str, started: float
    ) -> list[dict[str, Any]]:
        # The official sample downloads the result without the token. A
        # download is safe to repeat; a stalled one is tried again.
        response = None

        for attempt in range(1, DOWNLOAD_ATTEMPTS + 1):
            timeout = min(self._timeout(started), DOWNLOAD_TIMEOUT_SECONDS)

            try:
                response = self._transport("GET", json_url, {}, None, timeout)
                break
            except TransportError as error:
                left = self.deadline_seconds - (self._clock() - started)

                if attempt < DOWNLOAD_ATTEMPTS and left > 1.0:
                    logger.warning(
                        "Result download of job %s stalled (%s); trying again.",
                        job_id,
                        error,
                    )
                    continue

                raise HostedOcrUnavailable(
                    f"Result of job {job_id} could not be downloaded."
                ) from None

        if response.status != 200:
            raise HostedOcrUnavailable(
                f"Result of job {job_id} could not be downloaded (HTTP {response.status})."
            )

        pages = _pages_from_jsonl(response.body)

        if not pages:
            raise HostedOcrJobFailed(f"Result of job {job_id} contained no pages.")

        return pages

    # Login header with the token (Header na may token)
    def _headers(self) -> dict[str, str]:
        return {"Authorization": f"{self.auth_scheme} {self._token}"}


# ==========================
# Helpers
# ==========================


# Public URL Baidu uses to get the image (Public URL para sa larawan)
def _source_base_url_from_environment() -> str:
    """Public URL Baidu downloads images from, or "" to upload them.

    PADDLEOCR_SOURCE_BASE_URL is the full base (…/api/ocr-source); on Render
    it defaults to RENDER_EXTERNAL_URL + /api/ocr-source, which Render sets
    for every web service. PADDLEOCR_SUBMIT_MODE=upload always uploads.
    """

    if os.getenv("PADDLEOCR_SUBMIT_MODE", "").strip().lower() == SUBMIT_BY_UPLOAD:
        return ""

    explicit = os.getenv("PADDLEOCR_SOURCE_BASE_URL", "").strip()

    if explicit:
        return explicit.rstrip("/")

    render_url = os.getenv("RENDER_EXTERNAL_URL", "").strip().rstrip("/")

    return f"{render_url}{SOURCE_PATH}" if render_url else ""


# Stops if cancelled (Hihinto kapag kinansela)
def _stop_if_cancelled(cancel: Optional[threading.Event]) -> None:
    if cancel is not None and cancel.is_set():
        raise _Cancelled()


# Turns an HTTP error into the right error type (Tamang uri ng error)
def _error_for(status: int, payload: Any, context: str) -> HostedOcrError:
    code = payload.get("code") if isinstance(payload, dict) else None
    message = payload.get("msg") if isinstance(payload, dict) else None
    detail = f"{context}: HTTP {status}, code {code}, {message or 'no message'}"

    if status == 429 or code in QUOTA_CODES:
        return HostedOcrQuotaExceeded(detail)

    if code in JOB_GONE_CODES:
        return HostedOcrJobFailed(detail)

    if status in (401, 403) or status >= 500 or code in UNAVAILABLE_CODES:
        return HostedOcrUnavailable(detail)

    # Other 4xx: Baidu rejected this image (size, format, parameters).
    return HostedOcrJobFailed(detail)


# Builds a file upload body (Katawan ng file upload)
def _multipart(
    fields: dict[str, str],
    file_name: str,
    file_bytes: bytes,
) -> tuple[bytes, str]:
    boundary = f"----tactilelens{uuid.uuid4().hex}"
    parts: list[bytes] = []

    for key, value in fields.items():
        parts += [
            f"--{boundary}".encode(),
            f'Content-Disposition: form-data; name="{key}"'.encode(),
            b"",
            value.encode("utf-8"),
        ]

    parts += [
        f"--{boundary}".encode(),
        f'Content-Disposition: form-data; name="file"; filename="{file_name}"'.encode(),
        b"Content-Type: image/jpeg",
        b"",
        file_bytes,
        f"--{boundary}--".encode(),
        b"",
    ]

    return b"\r\n".join(parts), f"multipart/form-data; boundary={boundary}"


# Reads pages from the JSONL result (Binabasa ang page sa resulta)
def _pages_from_jsonl(body: bytes) -> list[dict[str, Any]]:
    """Keep only the page size and block fields of each prunedResult."""

    pages: list[dict[str, Any]] = []

    try:
        text = body.decode("utf-8")
    except UnicodeDecodeError:
        return pages

    for line in text.splitlines():
        if not line.strip():
            continue

        try:
            result = json.loads(line).get("result") or {}
        except (json.JSONDecodeError, AttributeError):
            continue

        for layout in result.get("layoutParsingResults") or []:
            pruned = layout.get("prunedResult") if isinstance(layout, dict) else None

            if not isinstance(pruned, dict):
                continue

            page = {field: pruned[field] for field in PAGE_FIELDS if field in pruned}
            page["parsing_res_list"] = [
                {field: block[field] for field in BLOCK_FIELDS if field in block}
                for block in pruned.get("parsing_res_list") or []
                if isinstance(block, dict)
            ]
            pages.append(page)

    return pages
