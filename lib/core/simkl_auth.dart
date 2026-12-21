import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:app_links/app_links.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';
import 'network.dart';

class SimklAuthState {
  const SimklAuthState({
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.isBusy = false,
    this.error,
  });

  final String? accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final bool isBusy;
  final String? error;

  bool get isSignedIn => accessToken != null && accessToken!.isNotEmpty;

  bool get isExpired =>
      expiresAt != null &&
      DateTime.now().isAfter(expiresAt!.subtract(const Duration(minutes: 2)));

  SimklAuthState copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    bool? isBusy,
    String? error,
    bool clearTokens = false,
    bool clearError = false,
  }) {
    return SimklAuthState(
      accessToken: clearTokens ? null : (accessToken ?? this.accessToken),
      refreshToken: clearTokens ? null : (refreshToken ?? this.refreshToken),
      expiresAt: clearTokens ? null : (expiresAt ?? this.expiresAt),
      isBusy: isBusy ?? this.isBusy,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class SimklAuthNotifier extends Notifier<SimklAuthState> {
  static const String _keyAccessToken = 'simkl_access_token';
  static const String _keyRefreshToken = 'simkl_refresh_token';
  static const String _keyExpiresAt = 'simkl_expires_at';
  static const String _keyCodeVerifier = 'simkl_code_verifier';
  static const String _keyOAuthState = 'simkl_oauth_state';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final AppLinks _appLinks = AppLinks();
  final Dio _dio = createAppDio();
  StreamSubscription<Uri>? _linkSubscription;

  @override
  SimklAuthState build() {
    ref.onDispose(() {
      _linkSubscription?.cancel();
    });
    Future.microtask(_initialize);
    return const SimklAuthState();
  }

  Future<void> _initialize() async {
    _linkSubscription = _appLinks.uriLinkStream.listen(_handleIncomingUri);
    final Uri? initial = await _appLinks.getInitialLink();
    if (initial != null) {
      await _handleIncomingUri(initial);
    }
    final String? token = await _storage.read(key: _keyAccessToken);
    final String? refresh = await _storage.read(key: _keyRefreshToken);
    final String? expiresRaw = await _storage.read(key: _keyExpiresAt);
    final DateTime? expires = expiresRaw != null
        ? DateTime.tryParse(expiresRaw)
        : null;
    if (token != null && token.isNotEmpty) {
      state = SimklAuthState(
        accessToken: token,
        refreshToken: refresh,
        expiresAt: expires,
      );
      if (state.isExpired && refresh != null && refresh.isNotEmpty) {
        await refreshAccessToken();
      }
    }
  }

  Future<void> startSignIn() async {
    if (AppConfig.simklClientId.isEmpty) {
      state = state.copyWith(error: 'Simkl client ID not configured');
      return;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final String verifier = _randomUrlSafe(64);
      final String challenge = _codeChallengeS256(verifier);
      final String oauthState = _randomUrlSafe(24);
      await _storage.write(key: _keyCodeVerifier, value: verifier);
      await _storage.write(key: _keyOAuthState, value: oauthState);

      final Uri uri = Uri.parse(AppConfig.simklAuthorizeUrl).replace(
        queryParameters: {
          'response_type': 'code',
          'client_id': AppConfig.simklClientId,
          'redirect_uri': AppConfig.simklRedirectUri,
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
          'state': oauthState,
        },
      );
      final bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        state = state.copyWith(
          isBusy: false,
          error: 'Could not open browser for Simkl sign-in',
        );
        return;
      }
      state = state.copyWith(isBusy: false);
    } catch (error) {
      state = state.copyWith(
        isBusy: false,
        error: 'Could not start Simkl sign-in: ${describeDioError(error)}',
      );
    }
  }

  Future<void> _handleIncomingUri(Uri uri) async {
    final Uri expected = Uri.parse(AppConfig.simklRedirectUri);
    if (uri.scheme != expected.scheme ||
        uri.host != expected.host ||
        uri.path != expected.path) {
      return;
    }
    final String? errorParam = uri.queryParameters['error'];
    if (errorParam != null) {
      state = state.copyWith(isBusy: false, error: 'Simkl sign-in cancelled');
      return;
    }
    final String? code = uri.queryParameters['code'];
    final String? incomingState = uri.queryParameters['state'];
    final String? storedState = await _storage.read(key: _keyOAuthState);
    final String? verifier = await _storage.read(key: _keyCodeVerifier);
    await _storage.delete(key: _keyOAuthState);
    await _storage.delete(key: _keyCodeVerifier);

    if (code == null ||
        code.isEmpty ||
        verifier == null ||
        (storedState != null && incomingState != storedState)) {
      state = state.copyWith(
        isBusy: false,
        error: 'Could not verify Simkl callback',
      );
      return;
    }

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final Response<dynamic> response = await _dio.post<dynamic>(
        AppConfig.simklTokenUrl,
        data: {
          'grant_type': 'authorization_code',
          'code': code,
          'client_id': AppConfig.simklClientId,
          'redirect_uri': AppConfig.simklRedirectUri,
          'code_verifier': verifier,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      await _persistTokenPayload(response.data);
    } catch (error) {
      state = state.copyWith(
        isBusy: false,
        error: 'Could not complete Simkl sign-in: ${describeDioError(error)}',
      );
    }
  }

  Future<String?> validAccessToken() async {
    if (!state.isSignedIn) {
      return null;
    }
    if (state.isExpired && state.refreshToken != null) {
      await refreshAccessToken();
    }
    return state.accessToken;
  }

  Future<void> refreshAccessToken() async {
    final String? refresh = state.refreshToken;
    if (refresh == null || refresh.isEmpty) {
      return;
    }
    try {
      final Response<dynamic> response = await _dio.post<dynamic>(
        AppConfig.simklTokenUrl,
        data: {
          'grant_type': 'refresh_token',
          'refresh_token': refresh,
          'client_id': AppConfig.simklClientId,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      await _persistTokenPayload(response.data);
    } catch (_) {
      await signOut();
    }
  }

  Future<void> _persistTokenPayload(dynamic data) async {
    if (data is! Map) {
      throw const AppNetworkException('Unexpected token response');
    }
    final String? access = data['access_token']?.toString();
    final String? refresh = data['refresh_token']?.toString();
    final int? expiresIn = (data['expires_in'] as num?)?.toInt();
    if (access == null || access.isEmpty) {
      throw const AppNetworkException('Missing access token');
    }
    final DateTime? expires = expiresIn != null
        ? DateTime.now().add(Duration(seconds: expiresIn))
        : null;
    await _storage.write(key: _keyAccessToken, value: access);
    if (refresh != null && refresh.isNotEmpty) {
      await _storage.write(key: _keyRefreshToken, value: refresh);
    }
    if (expires != null) {
      await _storage.write(
        key: _keyExpiresAt,
        value: expires.toIso8601String(),
      );
    }
    state = SimklAuthState(
      accessToken: access,
      refreshToken: refresh ?? state.refreshToken,
      expiresAt: expires,
    );
  }

  Future<void> signOut() async {
    final String? token = state.accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _dio.post<dynamic>(
          AppConfig.simklRevokeUrl,
          data: {'token': token, 'client_id': AppConfig.simklClientId},
          options: Options(contentType: Headers.formUrlEncodedContentType),
        );
      } catch (_) {}
    }
    await _storage.delete(key: _keyAccessToken);
    await _storage.delete(key: _keyRefreshToken);
    await _storage.delete(key: _keyExpiresAt);
    state = const SimklAuthState();
  }

  String _randomUrlSafe(int length) {
    const String chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final Random rng = Random.secure();
    return List.generate(
      length,
      (_) => chars[rng.nextInt(chars.length)],
    ).join();
  }

  String _codeChallengeS256(String verifier) {
    final Digest digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }
}

final simklAuthProvider = NotifierProvider<SimklAuthNotifier, SimklAuthState>(
  SimklAuthNotifier.new,
);
