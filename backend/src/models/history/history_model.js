// GUIDE: Database queries for the History table.
// TAGALOG: Mga query sa database para sa History table.

const pool = require("../../config/database");

// ==========================
// Create History Record
// ==========================

// INSERT: saves a new scan (Nagse-save ng bagong scan)
const createHistory = async ({
  userId,
  title,
  recognizedContent,
  brailleContent = "",
  documentBlocks = [],
  documentPages = [],
  sourceImagePath = null,
  modelName = null,
  pipelineVersion = null,
  processingTimeMs = null,
}) => {
  const query = `
    INSERT INTO scan_history (
      user_id,
      title,
      recognized_content,
      braille_content,
      document_blocks,
      document_pages,
      source_image_path,
      model_name,
      pipeline_version,
      processing_time_ms
    )
    VALUES (
      $1,
      $2,
      $3,
      $4,
      $5::jsonb,
      $6::jsonb,
      $7,
      $8,
      $9,
      $10
    )
    RETURNING
      id,
      user_id,
      title,
      recognized_content,
      braille_content,
      document_blocks,
      document_pages,
      source_image_path,
      model_name,
      pipeline_version,
      processing_time_ms,
      created_at,
      updated_at;
  `;

  const values = [
    userId,
    title,
    recognizedContent,
    brailleContent,
    JSON.stringify(documentBlocks),
    JSON.stringify(documentPages),
    sourceImagePath,
    modelName,
    pipelineVersion,
    processingTimeMs,
  ];

  const result = await pool.query(query, values);

  return result.rows[0];
};

// ==========================
// Get User History
// ==========================

// SELECT: one page of the user's scans (Isang page ng scan ng user)
const getHistoryByUser = async ({ userId, limit, offset }) => {
  const query = `
    SELECT
      id,
      user_id,
      title,
      recognized_content,
      braille_content,
      document_blocks,
      document_pages,
      source_image_path,
      model_name,
      pipeline_version,
      processing_time_ms,
      created_at,
      updated_at
    FROM scan_history
    WHERE user_id = $1
    ORDER BY created_at DESC, id DESC
    LIMIT $2
    OFFSET $3;
  `;

  const result = await pool.query(query, [userId, limit, offset]);

  return result.rows;
};

// ==========================
// Count User History
// ==========================

// COUNT: total scans of the user (Bilang ng lahat ng scan)
const countHistoryByUser = async (userId) => {
  const query = `
    SELECT COUNT(*)::integer AS total
    FROM scan_history
    WHERE user_id = $1;
  `;

  const result = await pool.query(query, [userId]);

  return result.rows[0]?.total ?? 0;
};

// ==========================
// Get One Owned History Record
// ==========================

// SELECT: one scan by id (Isang scan gamit ang id)
const getHistoryById = async ({ historyId, userId }) => {
  const query = `
    SELECT
      id,
      user_id,
      title,
      recognized_content,
      braille_content,
      document_blocks,
      document_pages,
      source_image_path,
      model_name,
      pipeline_version,
      processing_time_ms,
      created_at,
      updated_at
    FROM scan_history
    WHERE id = $1
      AND user_id = $2;
  `;

  const result = await pool.query(query, [historyId, userId]);

  return result.rows[0] ?? null;
};

// ==========================
// Update Owned History Title
// ==========================

// UPDATE: changes the title (Pinapalitan ang title)
const updateHistoryTitle = async ({ historyId, userId, title }) => {
  const query = `
    UPDATE scan_history
    SET
      title = $1,
      updated_at = CURRENT_TIMESTAMP
    WHERE id = $2
      AND user_id = $3
    RETURNING
      id,
      user_id,
      title,
      recognized_content,
      braille_content,
      document_blocks,
      document_pages,
      source_image_path,
      model_name,
      pipeline_version,
      processing_time_ms,
      created_at,
      updated_at;
  `;

  const result = await pool.query(query, [title, historyId, userId]);

  return result.rows[0] ?? null;
};

// ==========================
// Delete Owned History Record
// ==========================

// DELETE: removes the scan (Binubura ang scan)
const deleteHistory = async ({ historyId, userId }) => {
  const query = `
    DELETE FROM scan_history
    WHERE id = $1
      AND user_id = $2
    RETURNING
      id,
      title,
      source_image_path;
  `;

  const result = await pool.query(query, [historyId, userId]);

  return result.rows[0] ?? null;
};

// ==========================
// Export
// ==========================

// Used by history_service.js (Ginagamit ng history_service.js)
module.exports = {
  createHistory,
  getHistoryByUser,
  countHistoryByUser,
  getHistoryById,
  updateHistoryTitle,
  deleteHistory,
};
