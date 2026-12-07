// GUIDE: History rules: checks and cleans data before using the database.
// TAGALOG: Mga patakaran ng History: sinusuri at nililinis ang data bago gamitin ang database.

const historyModel = require("../../models/history/history_model");

const DEFAULT_PAGE = 1;
const DEFAULT_LIMIT = 20;
const MAX_LIMIT = 100;

const MAX_TITLE_LENGTH = 150;
const MAX_CONTENT_LENGTH = 1_000_000;
const MAX_BRAILLE_LENGTH = 2_000_000;
const MAX_DOCUMENT_BLOCKS = 500;
const MAX_DOCUMENT_PAGES = 100;

// ==========================
// Custom Service Errors
// ==========================

// Error when the sent data is wrong (400) (Error kapag mali ang data)
class HistoryValidationError extends Error {
  constructor(message) {
    super(message);
    this.name = "HistoryValidationError";
    this.statusCode = 400;
  }
}

// Error when the scan is not found (404) (Error kapag walang nahanap)
class HistoryNotFoundError extends Error {
  constructor(message = "History record not found.") {
    super(message);
    this.name = "HistoryNotFoundError";
    this.statusCode = 404;
  }
}

// ==========================
// Create History
// ==========================

// Cleans the data then saves the scan (Nililinis tapos sine-save)
const createHistory = async ({
  userId,
  title,
  recognizedContent,
  brailleContent,
  documentBlocks,
  documentPages,
  modelName,
  pipelineVersion,
  processingTimeMs,
}) => {
  const validUserId = parsePositiveInteger(userId, "Authenticated user ID");

  const cleanTitle = normalizeOptionalString(
    title,
    "Untitled Scan",
    MAX_TITLE_LENGTH,
    "Title",
  );

  const cleanRecognizedContent = normalizeRequiredString(
    recognizedContent,
    MAX_CONTENT_LENGTH,
    "Recognized content",
  );

  const cleanBrailleContent = normalizeOptionalString(
    brailleContent,
    "",
    MAX_BRAILLE_LENGTH,
    "Braille content",
  );

  const cleanDocumentBlocks = normalizeDocumentBlocks(documentBlocks);

  const cleanDocumentPages = normalizeDocumentPages(documentPages);

  const cleanModelName = normalizeNullableString(modelName, 100, "Model name");

  const cleanPipelineVersion = normalizeNullableString(
    pipelineVersion,
    30,
    "Pipeline version",
  );

  const cleanProcessingTimeMs = normalizeProcessingTime(processingTimeMs);

  return historyModel.createHistory({
    userId: validUserId,
    title: cleanTitle,
    recognizedContent: cleanRecognizedContent,
    brailleContent: cleanBrailleContent,
    documentBlocks: cleanDocumentBlocks,
    documentPages: cleanDocumentPages,
    sourceImagePath: null,
    modelName: cleanModelName,
    pipelineVersion: cleanPipelineVersion,
    processingTimeMs: cleanProcessingTimeMs,
  });
};

// ==========================
// List User History
// ==========================

// Gets one page of scans + total count (Isang page ng scan at kabuuang bilang)
const listHistory = async ({
  userId,
  page = DEFAULT_PAGE,
  limit = DEFAULT_LIMIT,
}) => {
  const validUserId = parsePositiveInteger(userId, "Authenticated user ID");

  const validPage = normalizePaginationNumber(
    page,
    DEFAULT_PAGE,
    Number.MAX_SAFE_INTEGER,
    "Page",
  );

  const validLimit = normalizePaginationNumber(
    limit,
    DEFAULT_LIMIT,
    MAX_LIMIT,
    "Limit",
  );

  const offset = (validPage - 1) * validLimit;

  const [records, total] = await Promise.all([
    historyModel.getHistoryByUser({
      userId: validUserId,
      limit: validLimit,
      offset,
    }),
    historyModel.countHistoryByUser(validUserId),
  ]);

  return {
    records,
    pagination: {
      page: validPage,
      limit: validLimit,
      total,
      totalPages: total === 0 ? 0 : Math.ceil(total / validLimit),
    },
  };
};

// ==========================
// Get One History Record
// ==========================

// Gets one scan or throws not found (Isang scan o error kung wala)
const getHistory = async ({ historyId, userId }) => {
  const validHistoryId = parsePositiveInteger(historyId, "History ID");

  const validUserId = parsePositiveInteger(userId, "Authenticated user ID");

  const record = await historyModel.getHistoryById({
    historyId: validHistoryId,
    userId: validUserId,
  });

  if (!record) {
    throw new HistoryNotFoundError();
  }

  return record;
};

// ==========================
// Rename History
// ==========================

// Checks the title then renames (Sinusuri ang title tapos pinapalitan)
const renameHistory = async ({ historyId, userId, title }) => {
  const validHistoryId = parsePositiveInteger(historyId, "History ID");

  const validUserId = parsePositiveInteger(userId, "Authenticated user ID");

  const cleanTitle = normalizeRequiredString(title, MAX_TITLE_LENGTH, "Title");

  const record = await historyModel.updateHistoryTitle({
    historyId: validHistoryId,
    userId: validUserId,
    title: cleanTitle,
  });

  if (!record) {
    throw new HistoryNotFoundError();
  }

  return record;
};

// ==========================
// Delete History
// ==========================

// Deletes one scan (Binubura ang scan)
const removeHistory = async ({ historyId, userId }) => {
  const validHistoryId = parsePositiveInteger(historyId, "History ID");

  const validUserId = parsePositiveInteger(userId, "Authenticated user ID");

  const deletedRecord = await historyModel.deleteHistory({
    historyId: validHistoryId,
    userId: validUserId,
  });

  if (!deletedRecord) {
    throw new HistoryNotFoundError();
  }

  return deletedRecord;
};

// ==========================
// Validation Helpers
// ==========================

// Turns a value into a positive number (Ginagawang positibong numero)
const parsePositiveInteger = (value, fieldName) => {
  const parsedValue = Number(value);

  if (!Number.isSafeInteger(parsedValue) || parsedValue <= 0) {
    throw new HistoryValidationError(
      `${fieldName} must be a positive integer.`,
    );
  }

  return parsedValue;
};

// Trims text and checks it is not empty/too long (Inaayos ang text, bawal blangko o sobrang haba)
const normalizeRequiredString = (value, maximumLength, fieldName) => {
  if (typeof value !== "string") {
    throw new HistoryValidationError(`${fieldName} is required.`);
  }

  const cleanValue = value.trim();

  if (!cleanValue) {
    throw new HistoryValidationError(`${fieldName} must not be empty.`);
  }

  if (cleanValue.length > maximumLength) {
    throw new HistoryValidationError(
      `${fieldName} must not exceed ${maximumLength} characters.`,
    );
  }

  return cleanValue;
};

// Same but empty is allowed (Pareho pero puwedeng blangko)
const normalizeOptionalString = (
  value,
  fallbackValue,
  maximumLength,
  fieldName,
) => {
  if (value === undefined || value === null) {
    return fallbackValue;
  }

  if (typeof value !== "string") {
    throw new HistoryValidationError(`${fieldName} must be text.`);
  }

  const cleanValue = value.trim();

  if (!cleanValue) {
    return fallbackValue;
  }

  if (cleanValue.length > maximumLength) {
    throw new HistoryValidationError(
      `${fieldName} must not exceed ${maximumLength} characters.`,
    );
  }

  return cleanValue;
};

// Same but empty becomes null (Pareho pero null kapag blangko)
const normalizeNullableString = (value, maximumLength, fieldName) => {
  if (value === undefined || value === null) {
    return null;
  }

  if (typeof value !== "string") {
    throw new HistoryValidationError(`${fieldName} must be text.`);
  }

  const cleanValue = value.trim();

  if (!cleanValue) {
    return null;
  }

  if (cleanValue.length > maximumLength) {
    throw new HistoryValidationError(
      `${fieldName} must not exceed ${maximumLength} characters.`,
    );
  }

  return cleanValue;
};

// Checks the list of scanned blocks (Sinusuri ang listahan ng block)
const normalizeDocumentBlocks = (value) => {
  if (value === undefined || value === null) {
    return [];
  }

  if (!Array.isArray(value)) {
    throw new HistoryValidationError("Document blocks must be an array.");
  }

  if (value.length > MAX_DOCUMENT_BLOCKS) {
    throw new HistoryValidationError(
      `Document blocks must not contain more than ${MAX_DOCUMENT_BLOCKS} items.`,
    );
  }

  const containsInvalidBlock = value.some(
    (block) =>
      block === null || typeof block !== "object" || Array.isArray(block),
  );

  if (containsInvalidBlock) {
    throw new HistoryValidationError("Every document block must be an object.");
  }

  try {
    return JSON.parse(JSON.stringify(value));
  } catch {
    throw new HistoryValidationError("Document blocks contain invalid data.");
  }
};

// Checks the list of pages (Sinusuri ang listahan ng page)
const normalizeDocumentPages = (value) => {
  if (value === undefined || value === null) {
    return [];
  }

  if (!Array.isArray(value)) {
    throw new HistoryValidationError("Document pages must be an array.");
  }

  if (value.length > MAX_DOCUMENT_PAGES) {
    throw new HistoryValidationError(
      `Document pages must not contain more than ${MAX_DOCUMENT_PAGES} items.`,
    );
  }

  const containsInvalidPage = value.some(
    (page) => page === null || typeof page !== "object" || Array.isArray(page),
  );

  if (containsInvalidPage) {
    throw new HistoryValidationError("Every document page must be an object.");
  }

  const nestedBlockCount = value.reduce((total, page) => {
    const pageBlocks = Array.isArray(page.blocks) ? page.blocks.length : 0;

    return total + pageBlocks;
  }, 0);

  if (nestedBlockCount > MAX_DOCUMENT_BLOCKS) {
    throw new HistoryValidationError(
      `Document pages must not contain more than ${MAX_DOCUMENT_BLOCKS} total blocks.`,
    );
  }

  try {
    return JSON.parse(JSON.stringify(value));
  } catch {
    throw new HistoryValidationError("Document pages contain invalid data.");
  }
};

// Checks the scan time number (Sinusuri ang oras ng scan)
const normalizeProcessingTime = (value) => {
  if (value === undefined || value === null || value === "") {
    return null;
  }

  const parsedValue = Number(value);

  if (!Number.isFinite(parsedValue) || parsedValue < 0) {
    throw new HistoryValidationError(
      "Processing time must be a non-negative number.",
    );
  }

  return parsedValue;
};

// Checks page / limit numbers (Sinusuri ang page at limit)
const normalizePaginationNumber = (
  value,
  fallbackValue,
  maximumValue,
  fieldName,
) => {
  if (value === undefined || value === null || value === "") {
    return fallbackValue;
  }

  const parsedValue = Number(value);

  if (
    !Number.isSafeInteger(parsedValue) ||
    parsedValue <= 0 ||
    parsedValue > maximumValue
  ) {
    throw new HistoryValidationError(
      `${fieldName} must be between 1 and ${maximumValue}.`,
    );
  }

  return parsedValue;
};

// Used by history_controller.js (Ginagamit ng history_controller.js)
module.exports = {
  createHistory,
  listHistory,
  getHistory,
  renameHistory,
  removeHistory,
  HistoryValidationError,
  HistoryNotFoundError,
};
