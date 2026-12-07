// GUIDE: Database queries for users (accounts).
// TAGALOG: Mga query sa database para sa mga user o account.

const pool = require("../../config/database");

// ==========================
// Create Local User
// ==========================

// INSERT: new email account (Bagong account gamit ang email)
const createUser = async (
  firstName,
  lastName,
  email,
  hashedPassword,
  role,
) => {
  const query = `
    INSERT INTO users (
      first_name,
      last_name,
      email,
      password,
      role
    )
    VALUES ($1, $2, $3, $4, $5)
    RETURNING
      id,
      first_name,
      last_name,
      email,
      role,
      google_sub,
      created_at;
  `;

  const values = [
    firstName,
    lastName,
    email,
    hashedPassword,
    role,
  ];

  const result = await pool.query(query, values);

  return result.rows[0];
};

// ==========================
// Create Google User
// ==========================

// INSERT: new Google account (Bagong account gamit ang Google)
const createGoogleUser = async ({
  firstName,
  lastName,
  email,
  googleSub,
  role,
}) => {
  const query = `
    INSERT INTO users (
      first_name,
      last_name,
      email,
      password,
      role,
      google_sub
    )
    VALUES ($1, $2, $3, NULL, $4, $5)
    RETURNING
      id,
      first_name,
      last_name,
      email,
      role,
      google_sub,
      created_at;
  `;

  const values = [
    firstName,
    lastName,
    email,
    role,
    googleSub,
  ];

  const result = await pool.query(query, values);

  return result.rows[0];
};

// ==========================
// Find User By Email
// ==========================

// Finds a user by email (Hinahanap ang user gamit ang email)
const findUserByEmail = async (email) => {
  const query = `
    SELECT
      id,
      first_name,
      last_name,
      email,
      password,
      role,
      google_sub,
      created_at
    FROM users
    WHERE LOWER(email) = LOWER($1)
    LIMIT 1;
  `;

  const result = await pool.query(query, [email]);

  return result.rows[0];
};

// ==========================
// Find User By Google Subject
// ==========================

// Finds a user by Google id (Hinahanap gamit ang Google id)
const findUserByGoogleSub = async (googleSub) => {
  const query = `
    SELECT
      id,
      first_name,
      last_name,
      email,
      password,
      role,
      google_sub,
      created_at
    FROM users
    WHERE google_sub = $1
    LIMIT 1;
  `;

  const result = await pool.query(query, [googleSub]);

  return result.rows[0];
};

// ==========================
// Find User By ID
// ==========================

// Finds a user by id (Hinahanap gamit ang id)
const findUserById = async (userId) => {
  const query = `
    SELECT
      id,
      first_name,
      last_name,
      email,
      password,
      role,
      google_sub,
      created_at
    FROM users
    WHERE id = $1
    LIMIT 1;
  `;

  const result = await pool.query(query, [userId]);

  return result.rows[0];
};

// ==========================
// Update User Password
// ==========================

// Saves a new password hash (Sine-save ang bagong password hash)
const updateUserPassword = async (
  userId,
  hashedPassword,
) => {
  const query = `
    UPDATE users
    SET password = $2
    WHERE id = $1
    RETURNING
      id,
      first_name,
      last_name,
      email,
      role,
      google_sub,
      created_at;
  `;

  const result = await pool.query(query, [
    userId,
    hashedPassword,
  ]);

  return result.rows[0];
};

// Keep exports after every const function has been initialized.
// Used by auth_controller.js (Ginagamit ng auth_controller.js)
module.exports = {
  createUser,
  createGoogleUser,
  findUserByEmail,
  findUserByGoogleSub,
  findUserById,
  updateUserPassword,
};