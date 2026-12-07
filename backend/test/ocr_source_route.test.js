// GUIDE: Automatic tests for ocr source route. Run with: npm test (in backend).
// TAGALOG: Awtomatikong test para sa ocr source route. Tinitiyak na tama pa rin ang code.

const { test, beforeEach, afterEach } = require("node:test");
const assert = require("node:assert/strict");

const {
  relayOcrSource,
} = require("../src/routes/scan/ocr_source_routes");

const SECRET = "test-service-key-not-real";
const NAME = `${"A".repeat(42)}_.jpg`;
const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0x00, 0x01]);

const originalFetch = globalThis.fetch;
const originalEnvironment = { ...process.env };
let calls;

const fakeResponse = () => {
  const res = { statusCode: null, headers: {}, body: null };
  res.status = (code) => {
    res.statusCode = code;
    return res;
  };
  res.set = (name, value) => {
    res.headers[name] = value;
    return res;
  };
  res.send = (body) => {
    res.body = body;
    return res;
  };
  res.json = (body) => {
    res.body = body;
    return res;
  };
  return res;
};

const relay = async (name) => {
  const res = fakeResponse();
  await relayOcrSource({ params: { name } }, res);
  return res;
};

const aiAnswers = (status, body) => {
  globalThis.fetch = async (url, options) => {
    calls.push({ url, options });
    return new Response(body, { status });
  };
};

beforeEach(() => {
  calls = [];
  process.env.AI_SERVICE_URL = "http://ai.example.invalid/";
  process.env.AI_SERVICE_SECRET = SECRET;
});

afterEach(() => {
  globalThis.fetch = originalFetch;
  process.env = { ...originalEnvironment };
});

test("relays a waiting image from the AI service with the service key", async () => {
  aiAnswers(200, JPEG);

  const res = await relay(NAME);

  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, `http://ai.example.invalid/api/ocr-source/${NAME}`);
  assert.equal(calls[0].options.headers["X-Service-Key"], SECRET);
  assert.equal(res.statusCode, 200);
  assert.equal(res.headers["Content-Type"], "image/jpeg");
  assert.equal(res.headers["Cache-Control"], "no-store");
  assert.deepEqual(res.body, JPEG);
});

test("a finished or unknown image is 404", async () => {
  aiAnswers(404, JSON.stringify({ detail: "Not found." }));

  const res = await relay(NAME);

  assert.equal(res.statusCode, 404);
});

test("a malformed name never reaches the AI service", async () => {
  aiAnswers(200, JPEG);

  for (const name of ["short.jpg", `${"A".repeat(43)}.png`, "..%2F..%2Fhealth", `${"A".repeat(42)}/.jpg`]) {
    const res = await relay(name);
    assert.equal(res.statusCode, 404, name);
  }

  assert.equal(calls.length, 0);
});

test("the AI service being down is 503, not a crash", async () => {
  globalThis.fetch = async () => {
    throw new TypeError("fetch failed");
  };

  const res = await relay(NAME);

  assert.equal(res.statusCode, 503);
});
