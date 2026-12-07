// GUIDE: URL list for /api/materials. All need login.
// TAGALOG: Listahan ng URL para sa /api/materials. Kailangan naka-login.

const express = require("express");

const materialController = require("../../controllers/materials/material_controller");

const { authenticateToken } = require("../../middleware/auth/auth_middleware");

   const uploadMaterial = require("../../middleware/materials/upload_material_middleware");

   const { validateMaterialFileContent } = require("../../middleware/materials/validate_material_file_middleware");

const router = express.Router();

// Every Materials route requires a valid JWT.
// Every route below needs a valid token (Kailangan ng token sa lahat ng route sa baba)
router.use(authenticateToken);

   // ==========================
   // Upload Material
   // ==========================

   router.post(
     "/upload",
     uploadMaterial.single("file"),
     validateMaterialFileContent,
     materialController.uploadMaterial,
   );


// ==========================
// Get All Owned Materials
// ==========================

router.get("/", materialController.getAllMaterials);

// ==========================
// Get One Owned Material
// ==========================

router.get("/:id", materialController.getMaterialById);


// ==========================
// Get One Owned Material File
// ==========================

router.get("/:id/file", materialController.getMaterialFile);

// ==========================
// Move Owned Material to Folder
// ==========================

router.patch("/:id/folder", materialController.moveMaterialToFolder);

// ==========================
// Delete One Owned Material
// ==========================

router.delete("/:id", materialController.deleteMaterial);

// ==========================
// Export
// ==========================

module.exports = router;
