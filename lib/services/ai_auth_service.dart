import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AiAuthService {
  AiAuthService._();

  static final AiAuthService instance = AiAuthService._();
  static final FlutterAppAuth _appAuth = FlutterAppAuth();
  static final FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _issuer = String.fromEnvironment('AI_AUTH_ISSUER');
  static const String _clientId = String.fromEnvironment('AI_AUTH_CLIENT_ID');
  static const String _redirectUri = String.fromEnvironment(
    'AI_AUTH_REDIRECT_URI',
    defaultValue: 'com.mostafastar.aiphotoeditor:/oauthredirect',
  );
  static const String _audience = String.fromEnvironment('AI_AUTH_AUDIENCE');
  static const String _scopesValue = String.fromEnvironment(
    'AI_AUTH_SCOPES',
    defaultValue: 'openid,profile,email,offline_access',
  );

  static const String _accessTokenKey = 'ai_oidc_access_token';
  static const String _refreshTokenKey = 'ai_oidc_refresh_token';
  static const String _expiresAtKey = 'ai_oidc_expires_at';

  bool get isConfigured {
    final issuer = Uri.tryParse(_issuer);
    final redirect = Uri.tryParse(_redirectUri);
    return _clientId.isNotEmpty &&
        _audience.trim().isNotEmpty &&
        issuer != null &&
        issuer.scheme == 'https' &&
        issuer.host.isNotEmpty &&
        issuer.userInfo.isEmpty &&
        redirect != null &&
        redirect.hasScheme &&
        redirect.scheme.isNotEmpty &&
        redirect.userInfo.isEmpty &&
        redirect.fragment.isEmpty;
  }

  List<String> get _scopes => _scopesValue
      .split(',')
      .map((scope) => scope.trim())
      .where((scope) => scope.isNotEmpty)
      .toSet()
      .toList();

  Map<String, String> get _additionalParameters =>
      _audience.isEmpty ? const <String, String>{} : <String, String>{
        // Providers such as Auth0 use this parameter to request an API audience.
        'audience': _audience,
      };

  Future<bool> signIn() async {
    if (!isConfigured) {
      throw StateError(
        'OIDC is not configured. Set AI_AUTH_ISSUER, AI_AUTH_CLIENT_ID, '
        'AI_AUTH_AUDIENCE, and AI_AUTH_REDIRECT_URI at build time.',
      );
    }

    try {
      final response = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          _clientId,
          _redirectUri,
          issuer: _issuer,
          scopes: _scopes,
          additionalParameters: _additionalParameters,
        ),
      );
      final accessToken = response.accessToken;
      if (accessToken == null || accessToken.isEmpty) {
        throw StateError('The identity provider did not return an access token.');
      }
      await _saveTokens(
        accessToken: accessToken,
        refreshToken: response.refreshToken,
        expiresAt: response.accessTokenExpirationDateTime,
      );
      return true;
    } on FlutterAppAuthUserCancelledException {
      return false;
    }
  }

  Future<String?> getAccessToken() async {
    if (!isConfigured) return null;

    final accessToken = await _storage.read(key: _accessTokenKey);
    final expiryText = await _storage.read(key: _expiresAtKey);
    final expiry = expiryText == null ? null : DateTime.tryParse(expiryText);
    if (accessToken != null &&
        accessToken.isNotEmpty &&
        expiry != null &&
        expiry.isAfter(DateTime.now().toUtc().add(const Duration(seconds: 60)))) {
      return accessToken;
    }

    final refreshToken = await _storage.read(key: _refreshTokenKey);
    if (refreshToken == null || refreshToken.isEmpty) {
      await signOut();
      return null;
    }

    try {
      final response = await _appAuth.token(
        TokenRequest(
          _clientId,
          _redirectUri,
          issuer: _issuer,
          refreshToken: refreshToken,
          scopes: _scopes,
          additionalParameters: _additionalParameters,
        ),
      );
      final refreshedAccessToken = response.accessToken;
      if (refreshedAccessToken == null || refreshedAccessToken.isEmpty) {
        await signOut();
        return null;
      }
      await _saveTokens(
        accessToken: refreshedAccessToken,
        refreshToken: response.refreshToken ?? refreshToken,
        expiresAt: response.accessTokenExpirationDateTime,
      );
      return refreshedAccessToken;
    } catch (_) {
      await signOut();
      return null;
    }
  }

  Future<void> signOut() async {
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _expiresAtKey);
  }

  Future<void> _saveTokens({
    required String accessToken,
    required String? refreshToken,
    required DateTime? expiresAt,
  }) async {
    await _storage.write(key: _accessTokenKey, value: accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _storage.write(key: _refreshTokenKey, value: refreshToken);
    } else {
      await _storage.delete(key: _refreshTokenKey);
    }
    if (expiresAt != null) {
      await _storage.write(
        key: _expiresAtKey,
        value: expiresAt.toUtc().toIso8601String(),
      );
    } else {
      await _storage.delete(key: _expiresAtKey);
    }
  }
}
