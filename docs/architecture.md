# Architecture

How a scan becomes Braille, online and on the device. Everything here is
taken from the code on `main`; file names are given so it can be checked.

## Overall flow

The start screen (`frontend/lib/screens/auth/auth_screen.dart`) decides
everything that follows. There is no switching between the two paths.

```
Start screen
├─ Sign In / Sign Up (email, or Google)  →  signed-in user  →  ONLINE only
│    Scan → crop → "Ready to scan?" (label: Scanning online)
│    → privacy notice (first time only: Continue online / Not now)
│    → app → Node backend → AI service → PaddleOCR-VL-1.6 (hosted) → Braille
│    → result screen; the server saves it to History (PostgreSQL)
│    Failure: a message with the reason and OK. Never scanned on the phone.
│
└─ Continue without an account  →  guest  →  ON THIS DEVICE only
     Scan → crop → "Ready to scan?" (label: Scanning on this device)
     → ONNX models + Liblouis on the phone → Braille
     → result screen; saved to History in SQLite on the phone
     Nothing is sent over the network.
```

## Components

| Part | Code | Role |
|---|---|---|
| Flutter app (Android) | `frontend/` | sign-in and guest mode, camera and gallery, crop, result view, Braille 1 / Braille 2, History, Materials, on-device scanning for guests |
| Node backend | `backend/` (Express 5, `pg`) | accounts (email + password, Google sign-in), JWT, scan proxy with limits, History, Materials and folders, the image link for the hosted OCR (`/api/ocr-source`) |
| AI service | `ai_service/` (FastAPI) | recognition (hosted PaddleOCR-VL API in production, or a local GPU pipeline), normalisation, formula guard, Braille via Liblouis |
| On-device pipeline | `frontend/android/app/src/main/kotlin/com/tactilelens/app/` | ONNX Runtime models and Liblouis (JNI), used for guests |

The app talks only to the backend. The backend calls the AI service with
the shared `X-Service-Key` header (`ai_service/services/security/service_key.py`);
only `/health` is open.

## Deployment

From `render.yaml`, `Dockerfile` and `start.sh`:

- One Render web service, `tactilelens-backend` (Docker, free plan,
  Singapore). One container runs both servers: the Node backend is the
  public one (port 5000); the AI service listens only on
  `127.0.0.1:8000` inside the container.
- The database is an external PostgreSQL over SSL (`DB_*` settings).
- Liblouis 3.38.0, the version the AI service is tested with and the app
  bundles, is built from the official release into `/opt/liblouis` (the
  download is checked against a pinned SHA-256). The build ends with
  `python -m services.braille.runtime_check`, which translates a sample
  sentence (UEB) and formula (Nemeth) and fails the build unless the cells
  match, so an image that would return scans without Braille is never
  deployed. (Debian's own `liblouis-bin` is older; its `lou_translate` has
  no `--display-table`.)
- The AI service uses the hosted engine (`PADDLEOCR_ENGINE=official_api`)
  with `PADDLEOCR_ACCESS_TOKEN`, a server-side secret.
- On the free plan the service sleeps when idle; the first request after
  that waits while it starts. The app has no short "is the server up"
  check, so a scan simply waits for it (within the 3-minute limit).
- `render.yaml` values override the defaults in the `Dockerfile` (for
  example `AI_SCAN_TIMEOUT_MS` 170000 and
  `PADDLEOCR_API_DEADLINE_SECONDS` 150).

## Scan modes: who can use what

| | Online | On this device |
|---|---|---|
| Guest (**Continue without an account**) | never | always |
| Signed-in user (email or Google) | always | never |

From `frontend/lib/screens/scan/scan_screen.dart`,
`frontend/lib/widgets/scan/scan_mode_widgets.dart` and
`frontend/lib/services/ai/ai_service.dart`:

- **The mode follows the account**: there are no Online / On-device
  buttons. The confirmation sheet shows a read-only label
  (`ScanModeLabel`): "Scanning online" for a signed-in user, "Scanning on
  this device" for a guest, each with one screen-reader label.
- **Guests** scan on the device only, with the offline models. A guest
  scan never uses the network, whatever the app was asked or built with.
- **Signed-in users** scan online only. There is no on-device backup: no
  internet, a dropped connection, a server error or no answer within the
  3-minute `requestTimeout` is reported in a dialog ("Online scan did not
  finish", the reason, "Check your internet connection and try again.",
  and one **OK** button). The page is never scanned on the device
  instead. If an online scan timed out, the server may still finish it and
  save it to History.
- **Privacy notice**: before a signed-in user's first online scan the app
  shows "Online scanning: Online scans are processed by a third-party
  service." with **Continue online** or **Not now**; Not now, or closing
  it, cancels the scan. Once Continue online is chosen it is not shown
  again, until the settings are reset.
- **Limits**: every online scan goes through the backend, which requires
  login and allows **one scan at a time per user** (a second one gets "A
  scan is already running…") and **30 scans per hour and 100 per day per
  user** (`SCAN_LIMIT_PER_HOUR`, `SCAN_LIMIT_PER_DAY`; counted in memory,
  reset when the backend restarts).
- **When the server refuses an online scan with a reason** (the hosted
  daily cap, the user's scan limit, another hosted API error), the dialog
  shows why, and for a scan limit when online scanning returns. Each scan
  is sent online at most once, with its own `Idempotency-Key`; the app
  never retries by itself. A running scan or an invalid image gets only a
  short message.
- **Cancelling a scan** (online only): the scanning overlay has a
  **Cancel** button. It only stops the app waiting: the request is not
  aborted, the server finishes the scan and saves it to History, and the
  app shows "This scan will finish in the background; you can scan again
  in up to 3 minutes. It may still appear in History when it finishes." A
  result or error that arrives later for the cancelled scan is dropped
  (`ScanRun`). Until the server finishes, a new online scan gets "A scan
  is already running…" (the server holds its one-scan lock until the AI
  service answers, at most 170 s). On-device scans have no Cancel: the
  native scan cannot be stopped and a second one must not run beside it.
  The confirmation sheet states the same limit: "Processing can take up
  to 3 minutes." (`ScanRun.processingTimeMessage`). A full cancel is
  proposed in [Full scan cancel (proposal)](#full-scan-cancel-proposal).
- **While a scan runs** (`ScanProgressOverlay`): four Braille cells
  spelling "scan" are written dot by dot (white on the navy card; the
  finish check mark is gold), fade, and repeat. Under them, one line names
  the real step, reported by `AIService.stage` (`ScanStage`):
  - online: "Reading the page online…" (one request to the server);
  - on this device: "Preparing the scanner…" (first scan only), then
    "Reading text and math…" (one native call, so text and math are not
    separate steps), then "Converting to Braille…".

  There are no percentages. When the result is ready, all dots fill and a
  check mark is drawn (about 0.3 s), then the result opens. TalkBack reads
  the step line when it changes and "Scan complete" at the end, never the
  animation. With reduce motion the cells are still and only the step line
  changes.
- **Every result screen** states how the page was processed: "Processed
  online (PaddleOCR-VL)." or "Processed on this device."
- **History** shows each saved scan as **Online** or **On this device**
  (and "Processed online" / "Processed on this device" in its details).
  It is read from the saved `pipeline_version`: on-device scans save
  `offline-onnx-v1` (`OfflineOcrService.pipelineVersion`), anything else
  came from the server (`ScanProcessingMode.fromPipelineVersion`).
  Records saved without a version show no label.
- **Where History is saved**: online scans are saved by the backend
  (PostgreSQL, per account); guest scans by the app (SQLite on the
  phone). `HistoryOutbox` keeps an app-side save of a signed-in user that
  could not reach the server and syncs it later ("Saved on this phone. It
  will sync when you're online."). Since signed-in users no longer scan on
  the device, the app makes no such saves itself; the outbox still syncs
  any that an earlier version left waiting.
- `AI_SCAN_MODE` (`--dart-define`: `session`, `offline`, `hybrid`,
  `remote`) is read by `AIService`, but the Scan screen creates its
  `AIService` with `session` explicitly, so the define does not change
  these rules.

## Online pipeline (signed-in users)

1. **App** (`frontend/lib/services/ai/ai_service.dart`): sends the image
   once to `POST /api/scan-document` with the login token and an
   `Idempotency-Key`. An image larger than 2000 px on its long side is
   first scaled down to 2000 px (lossless PNG;
   `AIService.onlineUploadMaxDimension`, the same size the AI service
   scales to, checked by a test). Waits up to 180 s.
2. **Backend** (`backend/src/routes/scan/`, `services/scan/`): login
   required; image type and size checked (20 MB); one scan in flight per
   user; 30 scans per hour and 100 per day per user; a repeated key
   replays the saved answer instead of scanning again. Forwards the image
   to the AI service and waits up to 170 s (`AI_SCAN_TIMEOUT_MS`). Errors
   carry a `code` and a `fallback_recommended` flag; the app shows the
   message and ignores the flag (signed-in users have no on-device
   option).
3. **AI service** (`ai_service/services/ocr/paddleocr_vl_service.py`):
   - prepare: EXIF orientation fixed, longest edge above 2000 px scaled
     down (Lanczos), re-encoded as JPEG quality 88;
   - recognise, one image at a time, with one of two engines
     (`PADDLEOCR_ENGINE`):
     - `official_api` (production, set in `render.yaml`): PaddleOCR's
       hosted API (Baidu AI Studio), model **PaddleOCR-VL-1.6**, through
       `official_api_client.py` (see below);
     - `local` (the code default, for development): the PaddleOCR-VL v1.6
       pipeline on this machine's GPU (`paddleocr[doc-parser]` 3.7.0,
       `paddlepaddle-gpu` 3.2.1);
   - structure: blocks get a unique reading order and id
     (`block_ordering.py`); tables are parsed from HTML into rows
     (`table_content_parser.py`); text is normalised
     (`ocr_content_normalizer.py`);
   - check formulas with the guard (below), then translate with Liblouis:
     text to UEB Grade 2 (`en-ueb-g2.ctb`), formulas and table rows to
     Nemeth (`en-us-mathtext.ctb`, after `braille_math_normalizer.py`).
4. **Backend** saves the result in the user's History (PostgreSQL) and
   returns it to the app.

### Hosted OCR job (`official_api_client.py`)

One asynchronous job per image, within a 150 s deadline
(`PADDLEOCR_API_DEADLINE_SECONDS`):

1. **Submit by link.** The prepared JPEG is kept in memory
   (`source_store.py`) under a random 43-character name, and Baidu is
   given a link to it: `{RENDER_EXTERNAL_URL}/api/ocr-source/<name>.jpg`.
   Baidu downloads the image from the public backend route
   (`backend/src/routes/scan/ocr_source_routes.js`), which fetches it from
   the AI service with the service key. The link works only while the job
   runs and is removed afterwards; unknown or malformed names get 404.
   Without a public URL (or with `PADDLEOCR_SUBMIT_MODE=upload`) the image
   is uploaded instead.
2. **Poll** the job every second (`PADDLEOCR_API_POLL_SECONDS`) until it
   is done or failed.
3. **Download** the JSON Lines result and keep only the block fields;
   Baidu's image links are dropped and never stored, logged or returned.

The route from Render (Singapore) to Baidu (Beijing) sometimes stalls a
connection, so short requests are cut and repeated on a new connection
while the deadline allows: a submit by link after 12 s, up to 4 times
(each counted as a page); each status check after 10 s; the result
download after 30 s, up to 3 times. Within one copy of the job, an
uploaded image, or a submit that got any answer, is never sent again.

A job that is not back after 15 s (`PADDLEOCR_HEDGE_AFTER_SECONDS`, 0 turns
it off) gets a second copy of the same request, and 15 s later a third
(`PADDLEOCR_MAX_JOBS`, at most 3). A copy that fails with an outage or a
stall is replaced at once. The first copy to finish is used and the others
stop; a new copy is sent only while at least 20 s of the deadline are left.
Each copy counts as a page. Same model and same image, so the reading does
not change; it only stops one stuck request from holding a scan for
minutes. A daily page cap of 2500
(`PADDLEOCR_DAILY_PAGE_CAP`, below Baidu's 3000) stops submissions before
Baidu's own limit.

### Timeouts

Ordered so each layer reports why it stopped: hosted job 150 s, backend
waiting for the AI service 170 s, app waiting for the backend 180 s
(`ai_service_client.js`, `render.yaml`).

## On-device pipeline (guests)

Runs on the phone's CPU with ONNX Runtime Android 1.21.1, 4 threads
(`OfflineDocumentPipeline.kt`, `offline_ocr_service.dart`):

1. `PP-DocLayoutV3`: page regions and reading order.
2. `PP-OCRv6` tiny detector + small recogniser: text lines.
3. Lines inside formula regions are set aside; formula regions are
   cropped and read by `PP-FormulaNet_plus-S` (LaTeX).
4. Text that looks like algebra is rerouted to the formula model.
5. Liblouis 3.38.0, built from `frontend/third_party/liblouis` and called
   through JNI: UEB Grade 2 for text, Nemeth for formulas.

Nothing leaves the phone. Results, History and Materials of guests are
kept in a local SQLite database.

## What differs

| | Online | On this device |
|---|---|---|
| who | signed-in users only | guests only |
| recogniser | PaddleOCR-VL-1.6 through the hosted API (production) or a local GPU | PP-DocLayoutV3 + PP-OCRv6 + PP-FormulaNet_plus-S |
| needs | internet; Render and Baidu reachable | nothing (models on the phone) |
| tables | parsed into rows, Braille per row (Nemeth) | read as text |
| held for review (no Braille) | roots (the Nemeth table has no radical) and any block whose Braille contains an undefined-symbol escape (a dot-7/8 cell) | roots, unsupported LaTeX, alignment markup, English words in formulas, the meaning holds, escapes; same rules and reason text as the server's checks, kept in sync by `ai_service/services/braille/fixtures/formula_guard_shared.json` |
| flagged for a check (Braille kept, note shown) | unsupported LaTeX, alignment markup, English words in formulas, leftover markup, the meaning holds (≠ ≤ ≥ ≈, exponent grouping, set braces), and (`ai_service/services/braille/syntax_holds.py`) malformed math (unbalanced brackets, doubled or dangling operators), math outside General Algebra (integrals, sums, products, limits, ∇, ∂), a text block that is only math (it gets UEB, not Nemeth) | low OCR confidence, a formula that failed or did not finish, fallback blocks |
| where the image goes | backend, AI service and Baidu (by link, only while the job runs) | nowhere |
| history | PostgreSQL, per account | SQLite on the phone |

## Image orientation

The scan screen stays portrait; turning the phone rotates the preview,
the crop box and the messages, not the layout.

- **Once, on the phone, right after capture or pick**
  (`frontend/lib/services/scan/image_orientation_service.dart`): the EXIF
  orientation is applied to the pixels, then all EXIF is removed
  (orientation, location, camera make), and the image is saved as a PNG.
  For the camera only, when the camera wrote no rotation, a photo taken
  sideways with portrait pixels is turned 90 degrees and one taken
  upside-down 180 degrees, from how the phone was held. If the camera
  wrote a rotation, it is trusted. Camera behaviour differs between
  phones; these rules are tested with generated images, not verified on
  every device.
- **Crop:** the teacher's crop is kept in image pixels, so rotating the
  phone keeps it; sideways the preview shows the part that fits.
- **Server, again before OCR** (`_prepare_image` in
  `ai_service/services/ocr/paddleocr_vl_service.py`): `ImageOps.exif_transpose`,
  since any client can send a rotated image. All 8 EXIF orientations are
  tested (`services/ocr/test_prepare_image_orientation.py`, generated
  images). The on-device pipeline also
  applies EXIF before its models.

## Braille 1 and Braille 2

Both services produce UEB Grade 2 (contracted). The app can show text as
**Braille 2** (contracted, the default) or **Braille 1** (uncontracted,
every letter spelled out); it re-translates the source text on the phone
with Liblouis (`frontend/lib/services/braille/braille_mode_translator.dart`).
Nemeth math and tables are never changed by this setting.

- If Braille 1 cannot be made, Braille 2 is shown with a visible banner
  ("Braille 1 could not be created for this page. Showing Braille 2
  (Contracted) instead."), which screen readers announce.
- Saved records say which grade they were saved in, under the mode
  buttons: History always saves Braille 2; a material saves the mode that
  was on screen (`saved_braille_mode` in each block; missing means
  Braille 2, the only grade before modes existed).

## Full scan cancel (proposal)

Not built. Today's Cancel (above) only stops the app waiting. A real
cancel needs all three layers, in this order:

1. **App**: abort the HTTP request (an `http.Client` per scan, closed on
   Cancel) and send `DELETE /api/scan-document/{Idempotency-Key}` so the
   server knows even if the connection drop is not noticed.
2. **Backend (Node)**: on the delete or a client disconnect
   (`req.on("close")`), abort the call to the AI service with an
   `AbortController`, release the user's scan lock (`abandonScan`) and do
   not save to History. The scan still counts toward the hourly and daily
   limits, since it may already have reached the hosted service.
3. **AI service (Python)**: a request that is cancelled stops between
   steps (before OCR, before Braille). A hosted PaddleOCR call already
   sent cannot be recalled and is still billed against the daily quota;
   the local engine can stop between pages only.

Open questions: whether a cancelled scan should count toward the limits
(proposed: yes), and whether History should show a scan the teacher
cancelled (proposed: no). On-device cancel would need a native stop flag
in the ONNX pipeline (an Android native change).

## Not part of the app

- `frontend/third_party/llama.cpp` and `PaddleOcrVlNative.kt` /
  `paddleocr_vl_bridge.cpp` are an on-device PaddleOCR-VL experiment.
  Its Dart benchmark screen (`paddle_onnx_benchmark.dart` and
  `paddleocr_vl_native_service.dart`) has been removed, so nothing in the
  app calls it any more. The native code (the Kotlin VL channel, the C++
  bridge and the llama.cpp CMake section) is still compiled into the
  Android build; removing it is a separate change.
- `tools/` holds evaluation and training tools; nothing there changes the
  app.
