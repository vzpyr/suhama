abstract final class AppConfig {
  static const String appName = 'Suhama';
  static const String appSlug = 'suhama';
  static const String packageId = 'com.vzpyr.suhama';

  static String _appVersion = '0.0.0';

  static String get appVersion => _appVersion;

  static String get userAgent => '$appSlug/$_appVersion';

  static void setAppVersion(String version) {
    final String trimmed = version.trim();
    if (trimmed.isNotEmpty) {
      _appVersion = trimmed;
    }
  }

  static const String simklClientId =
      '08eab29ed7846b2797fbe05ffb770ce957e1fa4c1e5e2fa0d9d795dad030f104';
  static const String simklApiBase = 'https://api.simkl.com';
  static const String simklDataBase = 'https://data.simkl.in';
  static const String simklOAuthDeviceUrl = '$simklApiBase/oauth2/device';
  static const String simklOAuthTokenUrl = '$simklApiBase/oauth2/token';
  static const String simklOAuthScope = 'media:read media:write';
  static const String simklPinUrl = 'https://simkl.com/pin';
  static const String anilistClientId = '25089';
  static const String anilistEndpoint = 'https://graphql.anilist.co';
  static const String anilistOAuthUrl =
      'https://anilist.co/api/v2/oauth/authorize?client_id=$anilistClientId&response_type=token';
  static const String hardcoverEndpoint =
      'https://api.hardcover.app/v1/graphql';
  static const String hardcoverApiKeysUrl = 'https://hardcover.app/account/api';
  static const String discordApplicationId = '1586501127120363694';
  static const String discordApiBase = 'https://discord.com/api/v10';
  static const String discordGatewayUrl =
      'wss://gateway.discord.gg/?v=10&encoding=json';
  static const String discordLoginUrl = 'https://discord.com/login';
}
