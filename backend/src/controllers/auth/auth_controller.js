// GUIDE: Handles login, sign up, Google sign-in, change password and forgot password requests.
// TAGALOG: Dito pinoproseso ang login, sign up, Google sign-in, pagpalit at pag-reset ng password.

const crypto = require("crypto");
const bcrypt = require("bcrypt");
const jwt = require("jsonwebtoken");

const {
  createUser,
  createGoogleUser,
  findUserByEmail,
  findUserByGoogleSub,
  findUserById,
  updateUserPassword,
} = require("../../models/users/userModel");

const {
  findLatestPasswordResetRequest,
  createPasswordResetToken,
  findActivePasswordResetToken,
  incrementPasswordResetAttempts,
  invalidatePasswordResetToken,
  consumeTokenAndUpdatePassword,
} = require("../../models/auth/passwordResetModel");

const {
  GoogleAuthServiceError,
  verifyGoogleIdToken,
} = require("../../services/auth/google_auth_service");

const {
  sendPasswordResetCode,
} = require("../../services/email/email_service");

const TOKEN_EXPIRATION = process.env.JWT_EXPIRES_IN || "7d";

const ALLOWED_ROLES = new Set(["Student", "Educator"]);
const PASSWORD_MINIMUM_LENGTH = 8;
const PASSWORD_MAXIMUM_LENGTH = 128;

const PASSWORD_RESET_CODE_LENGTH = 6;
const PASSWORD_RESET_MINIMUM_RESPONSE_TIME_MS = 750;

// Reads a number setting from .env, uses default if missing (Kinukuha ang numero sa .env, default kung wala)
const readPositiveIntegerEnvironment = (
  name, 
  fallbackValue,
) => {
  const parsedValue = Number.parseInt(
    process.env[name] || "",
    10,
  );

  return Number.isInteger(parsedValue) && parsedValue > 0
    ? parsedValue
    : fallbackValue;
};

 const PASSWORD_RESET_CODE_TTL_MINUTES = 
   readPositiveIntegerEnvironment( 
    "PASSWORD_RESET_CODE_TTL_MINUTES",
    10,
 );

 const PASSWORD_RESET_REQUEST_COOLDOWN_SECONDS =
  readPositiveIntegerEnvironment(
    "PASSWORD_RESET_REQUEST_COOLDOWN_SECONDS",
    60,
  );

// ==========================
// Helpers
// ==========================

// Gets the secret key used to sign login tokens (Kinukuha ang secret key para sa login token)
const getJwtSecret = () => {
  const secret = process.env.JWT_SECRET;

  if (!secret) {
    throw new Error("JWT_SECRET is not configured in the backend environment.");
  }

  return secret;
};

// Makes the JWT login token for the user (Gumagawa ng JWT login token para sa user)
const createAccessToken = (user) => {
  return jwt.sign(
    {
      role: user.role,
    },
    getJwtSecret(),
    {
      subject: String(user.id),
      expiresIn: TOKEN_EXPIRATION,
    },
  );
};

// Removes private fields like password before sending user data (Tinatanggal ang password bago ipadala ang user data)
const sanitizeUser = (user) => {
  return {
    id: user.id,
    first_name: user.first_name,
    last_name: user.last_name,
    email: user.email,
    role: user.role,
    auth_provider: user.google_sub ? "google" : "password",
  };
};

// Builds the reply after login/sign up: token + user (Binubuo ang sagot pagkatapos mag-login: token + user)
const createAuthenticationResponse = (user, message, isNewUser) => {
  return {
    success: true,
    message,
    token: createAccessToken(user),
    token_type: "Bearer",
    expires_in: TOKEN_EXPIRATION,
    is_new_user: isNewUser,
    user: sanitizeUser(user),
  };
};

// Cleans the role value (Inaayos ang value ng role)
const normalizeRole = (role) => {
  if (typeof role !== "string") {
    return "";
  }

  const normalizedRole = role.trim();

  return ALLOWED_ROLES.has(normalizedRole) ? normalizedRole : "";
};

// Secret key used to hash reset codes (Secret key para i-hash ang reset code)
const getPasswordResetSecret = () => {
  const secret = process.env.PASSWORD_RESET_SECRET?.trim();

  if (!secret) {
    throw new Error(
      "PASSWORD_RESET_SECRET is not configured.",
    );
  }

  return secret;
};

// Makes a random 6-digit reset code (Gumagawa ng random na 6-digit reset code)
const generatePasswordResetCode = () => {
  const maximumValue = 10 ** PASSWORD_RESET_CODE_LENGTH;

  return String(
    crypto.randomInt(0, maximumValue),
  ).padStart(PASSWORD_RESET_CODE_LENGTH, "0");
};

// Cleans the code the user typed (spaces, etc.) (Nililinis ang code na tinype ng user)
const normalizePasswordResetCode = (value) => {
  if (typeof value !== "string") {
    return "";
  }

  return value.replace(/\s+/g, "");
};

// Hashes the reset code so the real code is not saved (Hina-hash ang code para hindi mismong code ang naka-save)
const createPasswordResetTokenHash = ({
  userId,
  resetCode,
  expiresAt,
}) => {
  const payload = [
    userId,
    resetCode,
    expiresAt.toISOString(),
  ].join(":");

  return crypto
    .createHmac("sha256", getPasswordResetSecret())
    .update(payload)
    .digest("hex");
};

// Safely compares two hashes (Ligtas na pinaghahambing ang dalawang hash)
const passwordResetTokenHashesMatch = (
  expectedHash,
  receivedHash,
) => {
  const normalizedExpectedHash =
    expectedHash?.trim().toLowerCase() || "";

  const normalizedReceivedHash =
    receivedHash?.trim().toLowerCase() || "";

  if (
    !/^[a-f0-9]{64}$/.test(normalizedExpectedHash) ||
    !/^[a-f0-9]{64}$/.test(normalizedReceivedHash)
  ) {
    return false;
  }

  return crypto.timingSafeEqual(
    Buffer.from(normalizedExpectedHash, "hex"),
    Buffer.from(normalizedReceivedHash, "hex"),
  );
};

// Waits a fixed time so attackers cannot guess by speed (Naghihintay para hindi mahulaan sa bilis ng sagot)
const waitForMinimumPasswordResetResponseTime = async (
  startedAt,
) => {
  const elapsedMilliseconds = Date.now() - startedAt;

  const remainingMilliseconds =
    PASSWORD_RESET_MINIMUM_RESPONSE_TIME_MS -
    elapsedMilliseconds;

  if (remainingMilliseconds > 0) {
    await new Promise((resolve) => {
      setTimeout(resolve, remainingMilliseconds);
    });
  }
};

// ==========================
// Register Local User
// ==========================

// POST /register: creates a new email account (Gumagawa ng bagong account gamit ang email)
const register = async (req, res) => {
  try {
    const { first_name, last_name, email, password, role } = req.body;

    const normalizedRole = normalizeRole(role);

    if (!first_name || !last_name || !email || !password || !normalizedRole) {
      return res.status(400).json({
        success: false,
        message: "All registration fields and a valid role are required.",
      });
    }

    const normalizedEmail = email.trim().toLowerCase();

    const existingUser = await findUserByEmail(normalizedEmail);

    if (existingUser) {
      if (existingUser.google_sub) {
        return res.status(409).json({
          success: false,
          code: "google_email_already_registered",
          message:
            "This email is already registered with Google. Please sign in with Google instead.",
        });
      }

      return res.status(409).json({
        success: false,
        code: "email_already_registered",
        message: "This email is already registered. Please sign in instead.",
      });
    }

    const hashedPassword = await bcrypt.hash(password, 10);

    const user = await createUser(
      first_name.trim(),
      last_name.trim(),
      normalizedEmail,
      hashedPassword,
      normalizedRole,
    );

    return res.status(201).json({
      success: true,
      message: "Account created successfully.",
      user: sanitizeUser(user),
    });
  } catch (error) {
    console.error("Registration failed:", error);

    if (error.code === "23505") {
      return res.status(409).json({
        success: false,
        code: "email_already_registered",
        message: "Email is already registered.",
      });
    }

    return res.status(500).json({
      success: false,
      message: "Unable to create the account.",
    });
  }
};

// ==========================
// Login Local User
// ==========================

// POST /login: checks email + password then gives a token (Sinusuri ang email at password tapos nagbibigay ng token)
const login = async (req, res) => {
  try {
    const { email, password } = req.body;

    if (!email || !password) {
      return res.status(400).json({
        success: false,
        message: "Email and password are required.",
      });
    }

    const normalizedEmail = email.trim().toLowerCase();

    const user = await findUserByEmail(normalizedEmail);

    if (!user) {
      return res.status(401).json({
        success: false,
        code: "invalid_credentials",
        message: "Invalid email or password.",
      });
    }

    if (!user.password) {
      return res.status(401).json({
        success: false,
        code: "google_sign_in_required",
        message: "This account uses Continue with Google.",
      });
    }

    const isMatch = await bcrypt.compare(password, user.password);

    if (!isMatch) {
      return res.status(401).json({
        success: false,
        code: "invalid_credentials",
        message: "Invalid email or password.",
      });
    }

    return res
      .status(200)
      .json(createAuthenticationResponse(user, "Login successful.", false));
  } catch (error) {
    console.error("Login failed:", error);

    return res.status(500).json({
      success: false,
      message: "Unable to sign in.",
    });
  }
};

// ==========================
// Change Password
// ==========================

// PATCH /password: changes password of a logged-in user (Pinapalitan ang password ng naka-login na user)
const changePassword = async (req, res) => {
  try {
    const userId = req.user?.id;

    const {
      current_password: currentPassword,
      new_password: newPassword,
    } = req.body;

    if (!userId) {
      return res.status(401).json({
        success: false,
        code: "authentication_required",
        message: "Authentication is required.",
      });
    }

    if (
      typeof currentPassword !== "string" ||
      typeof newPassword !== "string" ||
      currentPassword.length === 0 ||
      newPassword.length === 0
    ) {
      return res.status(400).json({
        success: false,
        code: "password_fields_required",
        message: "Current password and new password are required.",
      });
    }

    if (
      newPassword.length < PASSWORD_MINIMUM_LENGTH ||
      newPassword.length > PASSWORD_MAXIMUM_LENGTH
    ) {
      return res.status(400).json({
        success: false,
        code: "invalid_new_password",
        message:
          "The new password must contain between 8 and 128 characters.",
      });
    }

    const user = await findUserById(userId);

    if (!user) {
      return res.status(404).json({
        success: false,
        code: "user_not_found",
        message: "The authenticated account could not be found.",
      });
    }

    if (!user.password) {
      return res.status(409).json({
        success: false,
        code: "google_password_managed",
        message:
          "This account uses Google Sign-In. Manage your password through your Google Account.",
      });
    }

    const currentPasswordIsValid = await bcrypt.compare(
      currentPassword,
      user.password,
    );

    if (!currentPasswordIsValid) {
      return res.status(401).json({
        success: false,
        code: "incorrect_current_password",
        message: "The current password is incorrect.",
      });
    }

    const passwordIsUnchanged = await bcrypt.compare(
      newPassword,
      user.password,
    );

    if (passwordIsUnchanged) {
      return res.status(400).json({
        success: false,
        code: "password_unchanged",
        message:
          "The new password must be different from your current password.",
      });
    }

    const hashedPassword = await bcrypt.hash(newPassword, 10);

    await updateUserPassword(userId, hashedPassword);

    return res.status(200).json({
      success: true,
      message: "Your password was changed successfully.",
    });
  } catch (error) {
    console.error("Password change failed:", error);

    return res.status(500).json({
      success: false,
      code: "password_change_failed",
      message: "Unable to change your password.",
    });
  }
};

// ==========================
// Request Password Reset
// ==========================

// POST /forgot-password: emails a reset code (Nagpapadala ng reset code sa email)
const requestPasswordReset = async (req, res) => {
  const startedAt = Date.now();

  const responsePayload = {
    success: true,
    code: "password_reset_requested",
    message:
      "If a password account exists for that email, a reset code will be sent shortly.",
    expires_in_minutes: PASSWORD_RESET_CODE_TTL_MINUTES,
  };

  try {
    const { email } = req.body || {};

    const normalizedEmail =
      typeof email === "string"
        ? email.trim().toLowerCase()
        : "";

    if (
      normalizedEmail.length > 0 &&
      normalizedEmail.length <= 320
    ) {
      const user = await findUserByEmail(normalizedEmail);

      const isLocalPasswordAccount =
        user &&
        user.password &&
        !user.google_sub;

      if (isLocalPasswordAccount) {
        const latestRequest =
          await findLatestPasswordResetRequest(user.id);

        const latestRequestTime = latestRequest
          ? new Date(latestRequest.created_at).getTime()
          : Number.NaN;

        const cooldownMilliseconds =
          PASSWORD_RESET_REQUEST_COOLDOWN_SECONDS * 1000;

        const cooldownIsActive =
          Number.isFinite(latestRequestTime) &&
          Date.now() - latestRequestTime <
            cooldownMilliseconds;

        if (!cooldownIsActive) {
          const resetCode = generatePasswordResetCode();

          const expiresAt = new Date(
            Date.now() +
              PASSWORD_RESET_CODE_TTL_MINUTES *
                60 *
                1000,
          );

          const tokenHash =
            createPasswordResetTokenHash({
              userId: user.id,
              resetCode,
              expiresAt,
            });

          const resetToken =
            await createPasswordResetToken({
              userId: user.id,
              tokenHash,
              expiresAt,
            });

          try {
            await sendPasswordResetCode({
              recipientEmail: user.email,
              recipientFirstName: user.first_name,
              resetCode,
              expiresInMinutes:
                PASSWORD_RESET_CODE_TTL_MINUTES,
            });
          } catch (emailError) {
            try {
              await invalidatePasswordResetToken(
                resetToken.id,
              );
            } catch (invalidationError) {
              console.error(
                "Unable to invalidate an undelivered password reset token:",
                invalidationError.message,
              );
            }

            console.error(
              "Password reset email delivery failed:",
              emailError.code || "unknown_email_error",
              emailError.message,
            );
          }
        }
      }
    }
  } catch (error) {
    console.error(
      "Password reset request failed:",
      error.message,
    );
  }

  await waitForMinimumPasswordResetResponseTime(
    startedAt,
  );

  return res.status(200).json(responsePayload);
};

// ==========================
// Reset Forgotten Password
// ==========================

// POST /reset-password: checks the code and saves the new password (Sinusuri ang code at sine-save ang bagong password)
const resetPassword = async (req, res) => {
  try {
    const {
      email,
      reset_code: rawResetCode,
      new_password: newPassword,
    } = req.body || {};

    const normalizedEmail =
      typeof email === "string"
        ? email.trim().toLowerCase()
        : "";

    const resetCode =
      normalizePasswordResetCode(rawResetCode);

    const resetCodePattern = new RegExp(
      `^\\d{${PASSWORD_RESET_CODE_LENGTH}}$`,
    );

    if (
      normalizedEmail.length === 0 ||
      normalizedEmail.length > 320 ||
      !resetCodePattern.test(resetCode) ||
      typeof newPassword !== "string" ||
      newPassword.length === 0
    ) {
      return res.status(400).json({
        success: false,
        code: "invalid_password_reset_request",
        message:
          "Email, reset code, and new password are required.",
      });
    }

    if (
      newPassword.length < PASSWORD_MINIMUM_LENGTH ||
      newPassword.length > PASSWORD_MAXIMUM_LENGTH
    ) {
      return res.status(400).json({
        success: false,
        code: "invalid_new_password",
        message:
          "The new password must contain between 8 and 128 characters.",
      });
    }

    const user = await findUserByEmail(normalizedEmail);

    if (
      !user ||
      !user.password ||
      user.google_sub
    ) {
      return res.status(400).json({
        success: false,
        code: "invalid_or_expired_reset_code",
        message:
          "The reset code is invalid or has expired.",
      });
    }

    const resetToken =
      await findActivePasswordResetToken(user.id);

    if (!resetToken) {
      return res.status(400).json({
        success: false,
        code: "invalid_or_expired_reset_code",
        message:
          "The reset code is invalid or has expired.",
      });
    }

    const expiresAt = new Date(
      resetToken.expires_at,
    );

    const submittedTokenHash =
      createPasswordResetTokenHash({
        userId: user.id,
        resetCode,
        expiresAt,
      });

    const resetCodeIsValid =
      passwordResetTokenHashesMatch(
        resetToken.token_hash,
        submittedTokenHash,
      );

    if (!resetCodeIsValid) {
      await incrementPasswordResetAttempts(
        resetToken.id,
      );

      return res.status(400).json({
        success: false,
        code: "invalid_or_expired_reset_code",
        message:
          "The reset code is invalid or has expired.",
      });
    }

    const passwordIsUnchanged = await bcrypt.compare(
      newPassword,
      user.password,
    );

    if (passwordIsUnchanged) {
      return res.status(400).json({
        success: false,
        code: "password_unchanged",
        message:
          "The new password must be different from your current password.",
      });
    }

    const hashedPassword = await bcrypt.hash(
      newPassword,
      10,
    );

    const updatedUser =
      await consumeTokenAndUpdatePassword({
        tokenId: resetToken.id,
        userId: user.id,
        hashedPassword,
      });

    if (!updatedUser) {
      return res.status(400).json({
        success: false,
        code: "invalid_or_expired_reset_code",
        message:
          "The reset code is invalid or has expired.",
      });
    }

    return res.status(200).json({
      success: true,
      code: "password_reset_successful",
      message:
        "Your password was reset successfully. Sign in using your new password.",
    });
  } catch (error) {
    console.error(
      "Password reset failed:",
      error.message,
    );

    return res.status(500).json({
      success: false,
      code: "password_reset_failed",
      message:
        "Unable to reset the password right now.",
    });
  }
};

// ==========================
// Google Authentication Error Handler
// ==========================

// Turns Google sign-in errors into clear replies (Ginagawang malinaw na sagot ang error ng Google sign-in)
const handleGoogleAuthenticationError = (error, res, fallbackMessage) => {
  console.error("Google authentication failed:", error);

  if (error instanceof GoogleAuthServiceError) {
    if (error.code === "google_not_configured") {
      return res.status(503).json({
        success: false,
        code: error.code,
        message: "Google authentication is temporarily unavailable.",
      });
    }

    if (error.code === "missing_google_token") {
      return res.status(400).json({
        success: false,
        code: error.code,
        message: error.message,
      });
    }

    return res.status(401).json({
      success: false,
      code: error.code,
      message: "The Google account could not be verified.",
    });
  }

  if (error.code === "23505") {
    return res.status(409).json({
      success: false,
      code: "google_account_conflict",
      message: "This Google account or email is already registered.",
    });
  }

  return res.status(500).json({
    success: false,
    code: "google_authentication_failed",
    message: fallbackMessage,
  });
};

// ==========================
// Register With Google
// ==========================

// POST /google/register: sign up using a Google account (Mag-sign up gamit ang Google account)
const registerWithGoogle = async (req, res) => {
  try {
    const { id_token, role } = req.body;

    if (!id_token) {
      return res.status(400).json({
        success: false,
        code: "missing_google_token",
        message: "A Google ID token is required.",
      });
    }

    const normalizedRole = normalizeRole(role);

    if (!normalizedRole) {
      return res.status(400).json({
        success: false,
        code: "role_required",
        message: "Choose Student or Educator to create your account.",
      });
    }

    const googleIdentity = await verifyGoogleIdToken(id_token);

    const existingGoogleUser = await findUserByGoogleSub(
      googleIdentity.googleSub,
    );

    if (existingGoogleUser) {
      return res.status(409).json({
        success: false,
        code: "google_account_already_registered",
        message:
          "This Google account is already registered. Please sign in instead.",
      });
    }

    const existingEmailUser = await findUserByEmail(googleIdentity.email);

    if (existingEmailUser) {
      return res.status(409).json({
        success: false,
        code: "account_link_required",
        message:
          "An account already uses this email. Please sign in using your password.",
      });
    }

    const user = await createGoogleUser({
      firstName: googleIdentity.firstName,
      lastName: googleIdentity.lastName,
      email: googleIdentity.email,
      role: normalizedRole,
      googleSub: googleIdentity.googleSub,
    });

    return res
      .status(201)
      .json(
        createAuthenticationResponse(
          user,
          "Google account created successfully.",
          true,
        ),
      );
  } catch (error) {
    return handleGoogleAuthenticationError(
      error,
      res,
      "Unable to create an account with Google.",
    );
  }
};

// ==========================
// Sign In With Google
// ==========================

// POST /google/login: log in using a Google account (Mag-login gamit ang Google account)
const loginWithGoogle = async (req, res) => {
  try {
    const { id_token } = req.body;

    if (!id_token) {
      return res.status(400).json({
        success: false,
        code: "missing_google_token",
        message: "A Google ID token is required.",
      });
    }

    const googleIdentity = await verifyGoogleIdToken(id_token);

    const existingGoogleUser = await findUserByGoogleSub(
      googleIdentity.googleSub,
    );

    if (existingGoogleUser) {
      return res
        .status(200)
        .json(
          createAuthenticationResponse(
            existingGoogleUser,
            "Google sign-in successful.",
            false,
          ),
        );
    }

    const existingEmailUser = await findUserByEmail(googleIdentity.email);

    if (existingEmailUser) {
      return res.status(409).json({
        success: false,
        code: "google_account_not_linked",
        message:
          "This email uses password sign-in and is not linked to Google.",
      });
    }

    return res.status(404).json({
      success: false,
      code: "google_account_not_found",
      message:
        "No TactileLens account was found for this Google account. Please sign up first.",
    });
  } catch (error) {
    return handleGoogleAuthenticationError(
      error,
      res,
      "Unable to sign in with Google.",
    );
  }
};

// Functions used by auth_routes.js (Mga function na ginagamit ng auth_routes.js)
module.exports = {
  register,
  login,
  changePassword,
  requestPasswordReset,
  resetPassword,
  registerWithGoogle,
  loginWithGoogle,
};