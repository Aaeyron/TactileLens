// GUIDE: Protects online scanning: scan limits per user, one scan at a time, no double scans.
// TAGALOG: Bantay sa online scan: limit kada user, isang scan lang sabay, walang dobleng scan.

// ==========================
// Scan guard: per-user limits, one scan at a time, Idempotency-Key
// ==========================
//
// Runs before the upload is read. The store decides; see
// services/scan/scan_guard_store.js. With the in-memory store, counts and
// saved answers reset when Node restarts, until the PostgreSQL version is
// added with the hosting changes.
//
// The app sends a new Idempotency-Key for each scan the teacher starts.
// A repeated request with the same key gets the saved answer instead of a
// second scan. Requests without a key are still limited and locked.

// Allowed format of the scan key (Tamang anyo ng scan key)
const IDEMPOTENCY_KEY = /^[A-Za-z0-9_-]{8,128}$/;

// Messages shown when the limit is reached (Mensahe kapag naabot ang limit)
const LIMIT_MESSAGES = {
  scan_hourly_limit: "You have reached the online scan limit for this hour.",
  scan_daily_limit: "You have reached the online scan limit for today.",
};

// A saved answer can be 50 KB or more. Sent while the app was still
// uploading the image, it reached the app cut off on Render (36,599 of
// 50,263 bytes), so it is sent once the image has been read and dropped.
// Sends the reply only after the whole upload is read (Sumasagot lang kapag tapos nang mabasa ang upload)
const replyAfterUpload = (req, reply) => {
  if (req.readableEnded) {
    return reply();
  }

  let replied = false;
  const replyOnce = () => {
    if (replied) return;
    replied = true;
    reply();
  };

  req.once("end", replyOnce);
  req.once("error", () => {
    replied = true;
  });
  req.resume();

  return undefined;
};

// Makes the guard function used before scanning (Gumagawa ng bantay bago mag-scan)
const createScanGuard = ({ store, now = Date.now }) =>
  async function scanGuard(req, res, next) {
    const userId = req.user.id;
    const idempotencyKey = req.get("Idempotency-Key");

    if (idempotencyKey !== undefined && !IDEMPOTENCY_KEY.test(idempotencyKey)) {
      return res.status(400).json({
        success: false,
        message: "The Idempotency-Key header is not valid.",
        code: "invalid_idempotency_key",
        fallback_recommended: false,
      });
    }

    const decision = await store.beginScan({ userId, idempotencyKey, now: now() });

    if (decision.outcome === "replay") {
      res.set("Idempotent-Replay", "true");
      return replyAfterUpload(req, () =>
        res.status(decision.statusCode).json(decision.body),
      );
    }

    if (decision.outcome === "in_progress") {
      return res.status(409).json({
        success: false,
        message: "A scan is already in progress for this account.",
        code: "scan_in_progress",
        fallback_recommended: false,
      });
    }

    if (decision.outcome === "limited") {
      res.set("Retry-After", String(decision.retryAfterSeconds));

      return res.status(429).json({
        success: false,
        message: LIMIT_MESSAGES[decision.code],
        code: decision.code,
        fallback_recommended: true,
        retry_after_seconds: decision.retryAfterSeconds,
      });
    }

    let settled = false;

    req.scanGuard = {
      // Called by the controller with the answer it sends.
      complete: async (statusCode, body) => {
        if (settled) return;
        settled = true;
        await store.completeScan({ userId, idempotencyKey, statusCode, body, now: now() });
      },
    };

    // If the request ends before the controller answers (for example an
    // upload error), release the lock without saving anything. Once the
    // controller has started a scan it always calls complete, even if the
    // app disconnects, so the lock is held until the AI call is over.
    // Frees the lock when the scan ends (Binubuksan ulit ang lock pag tapos ang scan)
    const release = () => {
      if (settled || req.scanStarted) return;
      settled = true;
      store.abandonScan({ userId, idempotencyKey });
    };

    res.on("finish", release);
    res.on("close", release);

    return next();
  };

// Used in scan_routes.js (Ginagamit sa scan_routes.js)
module.exports = {
  createScanGuard,
};
