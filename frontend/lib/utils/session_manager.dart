// GUIDE: Remembers who is using the app (signed-in user or guest) on the phone.
// TAGALOG: Tinatandaan kung sino ang gumagamit (naka-sign in o guest).

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SessionManager {
  const SessionManager._();

  // Active registered-user session.
  static const String userIdKey = 'user_id';
  static const String firstNameKey = 'first_name';
  static const String lastNameKey = 'last_name';
  static const String emailKey = 'email';
  static const String roleKey = 'role';
  static const String authProviderKey = 'auth_provider';

  static const String passwordAuthProvider = 'password';
  static const String googleAuthProvider = 'google';

  // Current session type.
  static const String guestModeKey = 'guest_mode';

  // Persistent Guest Profile stored on this device.
  static const String guestNicknameKey = 'guest_nickname';
  static const String guestRoleKey = 'guest_profile_role';

  static const int guestNicknameMaximumLength = 40;

  static const String studentRole = 'Student';
  static const String educatorRole = 'Educator';

  static const String _accessTokenKey = 'access_token';

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  // Saves user info after login (Sine-save ang user pagka-login)
  static Future<void> saveUser({
    required int id,
    required String firstName,
    required String lastName,
    required String email,
    required String role,
    required String authProvider,
  }) async {
    final String normalizedAuthProvider = _normalizeAuthProvider(authProvider);
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    // Preserve guest information created by older app versions before
    // replacing the active role with the registered account role.
    await _preserveLegacyGuestProfile(prefs);

    await Future.wait(<Future<bool>>[
      prefs.setInt(userIdKey, id),
      prefs.setString(firstNameKey, firstName.trim()),
      prefs.setString(lastNameKey, lastName.trim()),
      prefs.setString(emailKey, email.trim()),
      prefs.setString(roleKey, role.trim()),
      prefs.setString(authProviderKey, normalizedAuthProvider),
      prefs.setBool(guestModeKey, false),
    ]);

    // Do not remove guestNicknameKey or guestRoleKey here.
    // The device Guest Profile must survive account sign-in.
  }

  // Saves the login token (Sine-save ang token)
  static Future<void> saveAccessToken(String token) async {
    final String normalizedToken = token.trim();

    if (normalizedToken.isEmpty) {
      throw const FormatException('The authentication token cannot be empty.');
    }

    await _secureStorage.write(key: _accessTokenKey, value: normalizedToken);
  }

  // Reads the login token (Binabasa ang token)
  static Future<String?> getAccessToken() async {
    final String? token = await _secureStorage.read(key: _accessTokenKey);

    return _normalizeOptionalText(token);
  }

  static Future<bool> hasAccessToken() async {
    return await getAccessToken() != null;
  }

  // Saves guest nickname and role (Sine-save ang guest)
  static Future<void> saveGuest({
    required String nickname,
    required String role,
  }) async {
    final String normalizedNickname = _normalizeGuestNickname(nickname);
    final String normalizedRole = _normalizeGuestRole(role);
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    // Save both the persistent Guest Profile and the active guest session.
    await Future.wait(<Future<bool>>[
      prefs.setString(guestNicknameKey, normalizedNickname),
      prefs.setString(guestRoleKey, normalizedRole),
      prefs.setBool(guestModeKey, true),
      prefs.setString(roleKey, normalizedRole),
    ]);

    await _removeRegisteredUserPreferences(prefs);

    await _secureStorage.delete(key: _accessTokenKey);
  }

  // Edits guest profile (Ine-edit ang guest profile)
  static Future<void> updateGuestProfile({
    required String nickname,
    required String role,
  }) async {
    final String normalizedNickname = _normalizeGuestNickname(nickname);
    final String normalizedRole = _normalizeGuestRole(role);

    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await _preserveLegacyGuestProfile(prefs);

    final bool guestIsActive = prefs.getBool(guestModeKey) ?? false;

    if (!guestIsActive) {
      throw StateError(
        'A guest profile can only be edited while Guest Mode is active.',
      );
    }

    final String? existingNickname = _normalizeOptionalText(
      prefs.getString(guestNicknameKey),
    );

    final String? existingRole = _normalizeOptionalText(
      prefs.getString(guestRoleKey),
    );

    if (existingNickname == null || existingRole == null) {
      throw StateError('No saved guest profile was found on this device.');
    }

    await Future.wait(<Future<bool>>[
      prefs.setString(guestNicknameKey, normalizedNickname),
      prefs.setString(guestRoleKey, normalizedRole),
      prefs.setString(roleKey, normalizedRole),
      prefs.setBool(guestModeKey, true),
    ]);
  }

  // True if a guest profile exists (Totoo kung may guest profile)
  static Future<bool> hasGuestProfile() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await _preserveLegacyGuestProfile(prefs);

    final String? nickname = _normalizeOptionalText(
      prefs.getString(guestNicknameKey),
    );

    final String? guestRole = _normalizeOptionalText(
      prefs.getString(guestRoleKey),
    );

    return nickname != null && guestRole != null;
  }

  // Continues as the saved guest (Ituloy bilang guest)
  static Future<bool> activateSavedGuest() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await _preserveLegacyGuestProfile(prefs);

    final String? nickname = _normalizeOptionalText(
      prefs.getString(guestNicknameKey),
    );

    final String? guestRole = _normalizeOptionalText(
      prefs.getString(guestRoleKey),
    );

    if (nickname == null || guestRole == null) {
      return false;
    }

    await _removeRegisteredUserPreferences(prefs);

    await Future.wait(<Future<bool>>[
      prefs.setBool(guestModeKey, true),
      prefs.setString(roleKey, guestRole),
    ]);

    await _secureStorage.delete(key: _accessTokenKey);

    return true;
  }

  // Logs out (Mag-log out)
  static Future<void> logout() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    // End only the active session. The persistent Guest Profile remains.
    await _removeRegisteredUserPreferences(prefs);

    await Future.wait(<Future<bool>>[
      prefs.remove(roleKey),
      prefs.remove(guestModeKey),
    ]);

    await _secureStorage.delete(key: _accessTokenKey);
  }

  // Removes the guest profile (Tinatanggal ang guest profile)
  static Future<void> resetGuestProfile() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final bool guestIsActive = prefs.getBool(guestModeKey) ?? false;

    await Future.wait(<Future<bool>>[
      prefs.remove(guestNicknameKey),
      prefs.remove(guestRoleKey),
    ]);

    if (guestIsActive) {
      await Future.wait(<Future<bool>>[
        prefs.remove(roleKey),
        prefs.remove(guestModeKey),
      ]);
    }
  }

  // True if signed in (Totoo kung naka-sign in)
  static Future<bool> isLoggedIn() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final bool guestIsActive = prefs.getBool(guestModeKey) ?? false;

    if (guestIsActive) {
      return false;
    }

    final bool hasUser = prefs.containsKey(userIdKey);
    final bool hasToken = await hasAccessToken();

    return hasUser && hasToken;
  }

  // True if guest (Totoo kung guest)
  static Future<bool> isGuest() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    return prefs.getBool(guestModeKey) ?? false;
  }

  // Getters below read saved user info (Binabasa ang naka-save na info)
  static Future<int?> getUserId() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    return prefs.getInt(userIdKey);
  }

  static Future<String?> getFirstName() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    return _normalizeOptionalText(prefs.getString(firstNameKey));
  }

  static Future<String?> getLastName() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    return _normalizeOptionalText(prefs.getString(lastNameKey));
  }

  static Future<String?> getEmail() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    return _normalizeOptionalText(prefs.getString(emailKey));
  }

  static Future<String?> getRole() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    return _normalizeOptionalText(prefs.getString(roleKey));
  }

  static Future<String?> getGuestNickname() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    return _normalizeOptionalText(prefs.getString(guestNicknameKey));
  }

  static Future<String?> getGuestRole() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await _preserveLegacyGuestProfile(prefs);

    return _normalizeOptionalText(prefs.getString(guestRoleKey));
  }

  static Future<String?> getAuthProvider() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final String? authProvider = _normalizeOptionalText(
      prefs.getString(authProviderKey),
    );

    if (authProvider == passwordAuthProvider ||
        authProvider == googleAuthProvider) {
      return authProvider;
    }

    return null;
  }

  // Helpers below clean saved data (Katulong sa paglilinis ng data)
  static Future<void> _removeRegisteredUserPreferences(
    SharedPreferences prefs,
  ) async {
    await Future.wait(<Future<bool>>[
      prefs.remove(userIdKey),
      prefs.remove(firstNameKey),
      prefs.remove(lastNameKey),
      prefs.remove(emailKey),
      prefs.remove(authProviderKey),
    ]);
  }

  static Future<void> _preserveLegacyGuestProfile(
    SharedPreferences prefs,
  ) async {
    final String? existingGuestRole = _normalizeOptionalText(
      prefs.getString(guestRoleKey),
    );

    if (existingGuestRole != null) {
      return;
    }

    final bool guestIsActive = prefs.getBool(guestModeKey) ?? false;

    if (!guestIsActive) {
      return;
    }

    final String? nickname = _normalizeOptionalText(
      prefs.getString(guestNicknameKey),
    );

    final String? activeRole = _normalizeOptionalText(prefs.getString(roleKey));

    if (nickname == null || activeRole == null) {
      return;
    }

    await prefs.setString(guestRoleKey, activeRole);
  }

  static String _normalizeGuestNickname(String nickname) {
    final String normalizedNickname = nickname.trim();

    if (normalizedNickname.isEmpty) {
      throw const FormatException('The guest nickname cannot be empty.');
    }

    if (normalizedNickname.length > guestNicknameMaximumLength) {
      throw const FormatException(
        'The guest nickname cannot exceed 40 characters.',
      );
    }

    return normalizedNickname;
  }

  static String _normalizeGuestRole(String role) {
    final String normalizedRole = role.trim().toLowerCase();

    return switch (normalizedRole) {
      'student' => studentRole,
      'educator' => educatorRole,
      _ => throw const FormatException(
        'The guest role must be Student or Educator.',
      ),
    };
  }

  static String _normalizeAuthProvider(String authProvider) {
    final String normalizedProvider = authProvider.trim().toLowerCase();

    return switch (normalizedProvider) {
      passwordAuthProvider => passwordAuthProvider,
      googleAuthProvider => googleAuthProvider,
      _ => throw const FormatException(
        'The authentication provider must be password or google.',
      ),
    };
  }

  static String? _normalizeOptionalText(String? value) {
    final String normalizedValue = value?.trim() ?? '';

    return normalizedValue.isEmpty ? null : normalizedValue;
  }
}
