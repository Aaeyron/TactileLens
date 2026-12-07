// GUIDE: Public link where the online OCR (Baidu) downloads the scan image.
// TAGALOG: Link kung saan dina-download ng online OCR ang litrato ng scan.

// ==========================
// Images for the hosted OCR to download
// ==========================
//
// Uploading a page from Render to Baidu can take over a minute, so the AI
// service submits the job with a link instead, and Baidu downloads the
// image from this route. There is no login: Baidu cannot log in. Each
// link has a random 43-character name, works only while its scan runs,
// and is relayed from the AI service, which keeps the image in memory.

const express = require("express");

const RELAY_TIMEOUT_MS = 20000;

// Same form as the AI service's names: 32 random bytes, URL-safe base64.
const SOURCE_NAME = /^[A-Za-z0-9_-]{43}\.jpg$/;

// Reply 404 Not found (Sumagot ng 404)
const notFound = (res) =>
  res.status(404).json({ success: false, message: "Not found." });

// Gets the image from the AI service and passes it on (Kinukuha ang larawan sa AI service at ipinapasa)
const relayOcrSource = async (req, res) => {
  const { name } = req.params;
  const baseUrl = (process.env.AI_SERVICE_URL || "").trim().replace(/\/+$/, "");

  if (!SOURCE_NAME.test(name) || !baseUrl) {
    return notFound(res);
  }

  const headers = {};
  const serviceKey = (process.env.AI_SERVICE_SECRET || "").trim();

  if (serviceKey) {
    headers["X-Service-Key"] = serviceKey;
  }

  let response;
  let body;

  try {
    response = await fetch(`${baseUrl}/api/ocr-source/${name}`, {
      headers,
      signal: AbortSignal.timeout(RELAY_TIMEOUT_MS),
    });

    if (response.status !== 200) {
      return notFound(res);
    }

    body = Buffer.from(await response.arrayBuffer());
  } catch (error) {
    console.warn("OCR source relay failed:", error?.name ?? error);
    return res.status(503).json({ success: false, message: "Unavailable." });
  }

  console.info(`Hosted OCR downloaded its image (${body.length} bytes).`);

  res.set("Content-Type", "image/jpeg");
  res.set("Cache-Control", "no-store");
  res.set("X-Robots-Tag", "noindex");

  return res.status(200).send(body);
};

const router = express.Router();

// GET /api/ocr-source/<random name>.jpg
router.get("/:name", relayOcrSource);

module.exports = router;
module.exports.relayOcrSource = relayOcrSource;
module.exports.SOURCE_NAME = SOURCE_NAME;
