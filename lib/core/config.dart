abstract final class AppConfig {
  static const String appName = 'Suhama';
  static const String appSlug = 'suhama';
  static const String appVersion = '0.1.0';
  static const String packageId = 'me.suhama';
  static const String userAgent = 'suhama/0.1.0';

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
}
