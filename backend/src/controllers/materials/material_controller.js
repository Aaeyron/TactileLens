// GUIDE: Handles Materials requests: upload, list, open, move to folder, delete, and download the file.
// TAGALOG: Dito pinoproseso ang Materials: pag-upload, paglista, pagbukas, paglipat sa folder, pagbura at pag-download ng file.

const fs = require("fs");

const path = require("path");

const materialService = require("../../services/materials/material_service");

const ALLOWED_SOURCE_TYPES = new Set(["uploaded_file", "scan_result"]);

// ==========================
// Helpers
// ==========================

// Reads a required text field (Binabasa ang text na kailangan)
const readRequiredText = (value) => {
  return typeof value === "string" ? value.trim() : "";
};

// Reads text that may be empty (Binabasa ang text na puwedeng walang laman)
const readOptionalText = (value) => {
  const normalizedValue = readRequiredText(value);

  return normalizedValue.length > 0 ? normalizedValue : null;
};

// Reads a number that may be empty (Binabasa ang numero na puwedeng wala)
const readOptionalNumber = (value) => {
  if (value === undefined || value === null || value === "") {
    return null;
  }

  const parsedValue = Number(value);

  return Number.isFinite(parsedValue) ? parsedValue : null;
};

// Reads the scanned blocks sent as JSON (Binabasa ang mga block ng scan na JSON)
const readDocumentBlocks = (value) => {
  if (value === undefined || value === null || value === "") {
    return [];
  }

  const parsedValue = typeof value === "string" ? JSON.parse(value) : value;

  if (!Array.isArray(parsedValue)) {
    throw new TypeError("document_blocks must be a JSON array.");
  }

  return parsedValue;
};

// Reads the pages sent as JSON (Binabasa ang mga page na JSON)
const readDocumentPages = (value) => {
  if (value === undefined || value === null || value === "") {
    return [];
  }

  const parsedValue = typeof value === "string" ? JSON.parse(value) : value;

  if (!Array.isArray(parsedValue)) {
    throw new TypeError("document_pages must be a JSON array.");
  }

  const containsInvalidPage = parsedValue.some(
    (page) => page === null || typeof page !== "object" || Array.isArray(page),
  );

  if (containsInvalidPage) {
    throw new TypeError("Every document page must be a JSON object.");
  }

  return parsedValue;
};

// Reads and checks the material id from the URL (Kinukuha at sinusuri ang id sa URL)
const readMaterialId = (value) => {
  const materialId = Number(value);

  if (!Number.isInteger(materialId) || materialId <= 0) {
    return null;
  }

  return materialId;
};

// Deletes the uploaded file if saving failed (Binubura ang na-upload na file kapag pumalya ang pag-save)
const removeUploadedFile = async (file) => {
  if (!file?.path) {
    return;
  }

  try {
    await fs.promises.unlink(file.path);
  } catch (error) {
    if (error.code !== "ENOENT") {
      console.warn(
        "Failed to clean up an uploaded material file:",
        error.message,
      );
    }
  }
};

// ==========================
// Upload Material
// ==========================

// POST: saves a new material file + its details (Sine-save ang bagong material at detalye nito)
const uploadMaterial = async (req, res) => {
  let materialCreated = false;

  try {
    if (!req.file) {
      return res.status(400).json({
        success: false,
        message: "No file was uploaded.",
      });
    }

    const title = readRequiredText(req.body.title);
    const subject = readRequiredText(req.body.subject);

    if (!title || !subject) {
      await removeUploadedFile(req.file);

      return res.status(400).json({
        success: false,
        message: "Title and subject are required.",
      });
    }

    const sourceType =
      readOptionalText(req.body.source_type) ?? "uploaded_file";

    if (!ALLOWED_SOURCE_TYPES.has(sourceType)) {
      await removeUploadedFile(req.file);

      return res.status(400).json({
        success: false,
        message: "The material source type is invalid.",
      });
    }

    let documentBlocks;
    let documentPages;

    try {
      documentBlocks = readDocumentBlocks(req.body.document_blocks);
      documentPages = readDocumentPages(req.body.document_pages);
    } catch (error) {
      await removeUploadedFile(req.file);

      return res.status(400).json({
        success: false,
        message: error.message,
      });
    }

    const materialData = {
      user_id: req.user.id,
      title,
      subject,
      description: readOptionalText(req.body.description),
      file_name: req.file.filename,
      file_path: req.file.path,
      file_type: req.file.mimetype,
      file_size: req.file.size,
      source_type: sourceType,
      recognized_content: readRequiredText(req.body.recognized_content),
      braille_content: readRequiredText(req.body.braille_content),
      document_blocks: documentBlocks,
      document_pages: documentPages,
      model_name: readOptionalText(req.body.model_name),
      pipeline_version: readOptionalText(req.body.pipeline_version),
      processing_time_ms: readOptionalNumber(req.body.processing_time_ms),
    };

    const material = await materialService.createMaterial(materialData);

    materialCreated = true;

    return res.status(201).json({
      success: true,
      message: "Material saved successfully.",
      data: toPublicMaterial(material),
    });
  } catch (error) {
    if (!materialCreated) {
      await removeUploadedFile(req.file);
    }

    console.error("Failed to upload material:", error);

    return res.status(500).json({
      success: false,
      message: "Failed to save the material.",
    });
  }
};

// ==========================
// Get All Owned Materials
// ==========================

// GET: list of the user's materials (Listahan ng materials ng user)
const getAllMaterials = async (req, res) => {
  try {
    const materials = await materialService.getAllMaterials(req.user.id);

    return res.status(200).json({
      success: true,
      data: materials.map(toPublicMaterial),
    });
  } catch (error) {
    console.error("Failed to retrieve materials:", error);

    return res.status(500).json({
      success: false,
      message: "Failed to retrieve materials.",
    });
  }
};

// ==========================
// Get One Owned Material
// ==========================

// GET /:id: one material (Isang material)
const getMaterialById = async (req, res) => {
  try {
    const materialId = readMaterialId(req.params.id);

    if (materialId === null) {
      return res.status(400).json({
        success: false,
        message: "The material ID is invalid.",
      });
    }

    const material = await materialService.getMaterialById({
      materialId,
      userId: req.user.id,
    });

    if (!material) {
      return res.status(404).json({
        success: false,
        message: "Material not found.",
      });
    }

    return res.status(200).json({
      success: true,
      data: toPublicMaterial(material),
    });
  } catch (error) {
    console.error("Failed to retrieve material:", error);

    return res.status(500).json({
      success: false,
      message: "Failed to retrieve material.",
    });
  }
};

// ==========================
// Move Owned Material to Folder
// ==========================

// PATCH /:id/folder: moves a material to a folder (Inililipat ang material sa folder)
const moveMaterialToFolder = async (req, res) => {
  try {
    const materialId = readMaterialId(req.params.id);

    if (materialId === null) {
      return res.status(400).json({
        success: false,
        message: "The material ID is invalid.",
      });
    }

    if (!Object.prototype.hasOwnProperty.call(req.body, "folder_id")) {
      return res.status(400).json({
        success: false,
        message: "A folder ID is required.",
      });
    }

    const requestedFolderId = req.body.folder_id;

    let folderId = null;

    if (requestedFolderId !== null) {
      folderId = readMaterialId(requestedFolderId);

      if (folderId === null) {
        return res.status(400).json({
          success: false,
          message: "The folder ID is invalid.",
        });
      }
    }

    const material = await materialService.moveMaterialToFolder({
      materialId,
      folderId,
      userId: req.user.id,
    });

    if (!material) {
      return res.status(404).json({
        success: false,
        message: "The material or selected folder could not be found.",
      });
    }

    return res.status(200).json({
      success: true,
      message:
        folderId === null
          ? "Material removed from the folder."
          : "Material moved to the folder successfully.",
      data: toPublicMaterial(material),
    });
  } catch (error) {
    console.error("Failed to move material to folder:", error);

    return res.status(500).json({
      success: false,
      message: "Failed to move the material.",
    });
  }
};

// ==========================
// Delete One Owned Material
// ==========================

// DELETE /:id: deletes the material and its file (Binubura ang material at file nito)
const deleteMaterial = async (req, res) => {
  try {
    const materialId = readMaterialId(req.params.id);

    if (materialId === null) {
      return res.status(400).json({
        success: false,
        message: "The material ID is invalid.",
      });
    }

    const material = await materialService.deleteMaterial({
      materialId,
      userId: req.user.id,
    });

    if (!material) {
      return res.status(404).json({
        success: false,
        message: "Material not found.",
      });
    }

    return res.status(200).json({
      success: true,
      message: "Material deleted successfully.",
      data: toPublicMaterial(material),
    });
  } catch (error) {
    console.error("Failed to delete material:", error);

    return res.status(500).json({
      success: false,
      message: "Failed to delete material.",
    });
  }
};

// ==========================
// Public Material Shape
// ==========================

// Hides server-only fields (like file path) before sending (Itinatago ang mga field na pang-server lang)
const toPublicMaterial = (material) => {
  if (!material) {
    return material;
  }

  // Never send the server's disk path to the phone.
  const { file_path, ...publicFields } = material;

  return publicFields;
};

// ==========================
// Get One Owned Material File
// ==========================

const FILE_CONTENT_TYPES = {
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".png": "image/png",
  ".webp": "image/webp",
  ".bmp": "image/bmp",
  ".tif": "image/tiff",
  ".tiff": "image/tiff",
  ".pdf": "application/pdf",
};

// GET /:id/file: sends the actual file to the app (Ipinapadala ang mismong file sa app)
const getMaterialFile = async (req, res) => {
  const notFound = () =>
    res.status(404).json({
      success: false,
      message: "File not found.",
    });

  try {
    const materialId = readMaterialId(req.params.id);

    if (materialId === null) {
      return res.status(400).json({
        success: false,
        message: "The material ID is invalid.",
      });
    }

    const material = await materialService.getMaterialById({
      materialId,
      userId: req.user.id,
    });

    if (!material) {
      return notFound();
    }

    const safePath = materialService.resolveSafeUploadPath(material.file_path);

    if (!safePath) {
      return notFound();
    }

    const contentType = FILE_CONTENT_TYPES[path.extname(safePath).toLowerCase()];

    if (!contentType) {
      return notFound();
    }

    try {
      await fs.promises.access(safePath);
    } catch {
      return notFound();
    }

    res.setHeader("Content-Type", contentType);
    res.setHeader("X-Content-Type-Options", "nosniff");
    res.setHeader("Cache-Control", "private, max-age=300");

    return res.sendFile(safePath, (error) => {
      if (error && !res.headersSent) {
        notFound();
      }
    });
  } catch (error) {
    console.error("Failed to send material file:", error);

    return res.status(500).json({
      success: false,
      message: "Failed to load the material file.",
    });
  }
};

// ==========================
// Export
// ==========================

// Functions used by material_routes.js (Ginagamit ng material_routes.js)
module.exports = {
  uploadMaterial,
  getAllMaterials,
  getMaterialById,
  moveMaterialToFolder,
  deleteMaterial,
  getMaterialFile,
};
