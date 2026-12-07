// GUIDE: Saves uploaded material files to the uploads folder (uses multer).
// TAGALOG: Sine-save ang na-upload na file sa uploads folder (gamit ang multer).

const multer = require("multer");
const path = require("path");

// ==========================
// Storage Configuration
// ==========================

const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    cb(null, "uploads/materials/");
  },

  filename: (req, file, cb) => {
    const uniqueName = Date.now() + "-" + Math.round(Math.random() * 1e9);

    cb(null, uniqueName + path.extname(file.originalname).toLowerCase());
  },
});

// ==========================
// File Validation
// ==========================

// Allows only accepted file types (Pinapayagan lang ang tamang uri ng file)
const fileFilter = (req, file, cb) => {
  const allowedExtensions = [".pdf", ".jpg", ".jpeg", ".png"];

  const extension = path.extname(file.originalname).toLowerCase();

  if (allowedExtensions.includes(extension)) {
    file.mimetype =
      extension === ".pdf"
        ? "application/pdf"
        : "image/" + extension.replace(".", "");

    cb(null, true);
  } else {
    cb(new Error("Only PDF, JPG, JPEG, and PNG files are allowed."), false);
  }
};

// ==========================
// Upload Configuration
// ==========================

const uploadMaterial = multer({
  storage,
  fileFilter,

  limits: {
    fileSize: 20 * 1024 * 1024,
  },
});

// ==========================
// Export
// ==========================

// Used in material_routes.js (Ginagamit sa material_routes.js)
module.exports = uploadMaterial;