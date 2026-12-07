// GUIDE: Materials rules and safe file handling.
// TAGALOG: Mga patakaran ng Materials at ligtas na paghawak ng file.

const fs = require("fs");
const path = require("path");

const materialModel = require("../../models/materials/material_model");

const materialFolderModel = require("../../models/materials/material_folder_model");

const BACKEND_DIRECTORY = path.resolve(__dirname, "../../..");

const UPLOADS_DIRECTORY = path.join(BACKEND_DIRECTORY, "uploads");

// ==========================
// Resolve Safe Upload Path
// ==========================

// Makes sure the file path stays inside uploads (Siguradong nasa loob ng uploads ang file)
const resolveSafeUploadPath = (storedPath) => {
  if (typeof storedPath !== "string" || storedPath.trim().length === 0) {
    return null;
  }

  const resolvedFilePath = path.isAbsolute(storedPath)
    ? path.resolve(storedPath)
    : path.resolve(BACKEND_DIRECTORY, storedPath);

  const relativePath = path.relative(UPLOADS_DIRECTORY, resolvedFilePath);

  const isInsideUploadsDirectory =
    relativePath.length > 0 &&
    relativePath !== ".." &&
    !relativePath.startsWith(`..${path.sep}`) &&
    !path.isAbsolute(relativePath);

  return isInsideUploadsDirectory ? resolvedFilePath : null;
};

// ==========================
// Create Material
// ==========================

// Saves a material (Sine-save ang material)
const createMaterial = (materialData) => {
  return materialModel.createMaterial(materialData);
};

// ==========================
// Get All Owned Materials
// ==========================

// Lists materials of the user (Listahan ng materials)
const getAllMaterials = (userId) => {
  return materialModel.getAllMaterials(userId);
};

// ==========================
// Get One Owned Material
// ==========================

// Gets one material (Isang material)
const getMaterialById = ({ materialId, userId }) => {
  return materialModel.getMaterialById({
    materialId,
    userId,
  });
};

// ==========================
// Delete Stored File Safely
// ==========================

// Deletes the file from disk (Binubura ang file sa disk)
const deleteStoredFile = async (storedPath) => {
  if (typeof storedPath !== "string" || storedPath.trim().length === 0) {
    return;
  }

  const resolvedFilePath = path.isAbsolute(storedPath)
    ? path.resolve(storedPath)
    : path.resolve(BACKEND_DIRECTORY, storedPath);

  const relativePath = path.relative(UPLOADS_DIRECTORY, resolvedFilePath);

  const isInsideUploadsDirectory =
    relativePath.length > 0 &&
    !relativePath.startsWith("..") &&
    !path.isAbsolute(relativePath);

  if (!isInsideUploadsDirectory) {
    console.warn("Skipped deleting a file outside the uploads directory.");
    return;
  }

  try {
    await fs.promises.unlink(resolvedFilePath);
  } catch (error) {
    if (error.code !== "ENOENT") {
      console.warn(
        "Material record was deleted, but its uploaded file could not be removed:",
        error.message,
      );
    }
  }
};

// ==========================
// Delete One Owned Material
// ==========================

// Deletes the record and the file (Binubura ang record at file)
const deleteMaterial = async ({ materialId, userId }) => {
  const material = await materialModel.getMaterialById({
    materialId,
    userId,
  });

  if (!material) {
    return null;
  }

  const deletedMaterial = await materialModel.deleteMaterial({
    materialId,
    userId,
  });

  if (!deletedMaterial) {
    return null;
  }

  await deleteStoredFile(deletedMaterial.file_path);

  return deletedMaterial;
};

// ==========================
// Move Owned Material to Folder
// ==========================

// Moves to a folder (Inililipat sa folder)
const moveMaterialToFolder = ({ materialId, folderId, userId }) => {
  return materialFolderModel.moveMaterialToFolder({
    materialId,
    folderId,
    userId,
  });
};

// ==========================
// Export
// ==========================

// Used by material_controller.js (Ginagamit ng material_controller.js)
module.exports = {
  createMaterial,
  getAllMaterials,
  getMaterialById,
  moveMaterialToFolder,
  deleteMaterial,
  resolveSafeUploadPath,
};
