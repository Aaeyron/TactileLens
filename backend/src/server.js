// Loads settings from the .env file
// GUIDE: Starting point of the backend (Express server). Connects all routes.

require("dotenv").config();
require("./config/database");

const express = require("express");

const {
  warnAboutConfiguration,
} = require("./services/scan/ai_service_client");

warnAboutConfiguration();

const authRoutes = require("./routes/auth/auth_routes");

const materialRoutes = require("./routes/materials/material_routes");

const materialFolderRoutes = require("./routes/materials/material_folder_routes");

const historyRoutes = require("./routes/history/history_routes");

const scanRoutes = require("./routes/scan/scan_routes");

const ocrSourceRoutes = require("./routes/scan/ocr_source_routes");

// Creates the web server
const app = express();

// ==========================
// Middleware
// ==========================

app.use(
  express.json({
    limit: "5mb",
  }),
);

app.use(
  express.urlencoded({
    extended: true,
    limit: "5mb",
  }),
);

// ==========================
// Routes
// ==========================

// Authentication Routes
// Login / sign up URLs
app.use("/api/auth", authRoutes);

// Material Routes
// Materials URLs
app.use("/api/materials", materialRoutes);

// Material Folder Routes
// Folder URLs
app.use("/api/material-folders", materialFolderRoutes);

// Scan History Routes
// History URLs
app.use("/api/history", historyRoutes);

// Scan Routes (PaddleOCR-VL through the backend)
// Online scan URL
app.use("/api/scan-document", scanRoutes);

// Images the hosted OCR downloads during a scan (no login; see the route)
// Image link for the online OCR
app.use("/api/ocr-source", ocrSourceRoutes);

// ==========================
// Default Route
// ==========================

// Health check: shows the server is running
app.get("/", (req, res) => {
  return res.status(200).json({
    success: true,
    message: "Welcome to the TactileLens Backend API!",
  });
});

// ==========================
// Unknown Route Handler
// ==========================

// Unknown URL -> 404
app.use((req, res) => {
  return res.status(404).json({
    success: false,
    message: "API endpoint not found.",
  });
});

// ==========================
// Global Error Handler
// ==========================

// Catches errors not handled above
app.use((err, req, res, next) => {
  if (res.headersSent) {
    return next(err);
  }

  const status = err.status || err.statusCode || 500;

  if (status >= 500) {
    console.error(err);
  }

  if (status >= 500) {
    return res.status(500).json({
      success: false,
      message: "Internal server error.",
    });
  }

  return res.status(status).json({
    success: false,
    message: err.expose ? err.message : "Invalid request.",
  });
});

// ==========================
// Server
// ==========================

const PORT = process.env.PORT || 5000;

// Starts listening for requests
app.listen(PORT, "0.0.0.0", () => {
  console.log(`Server is running on port ${PORT}`);
});