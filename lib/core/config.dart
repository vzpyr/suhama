abstract final class AppConfig {
  static const String appName = 'Tsuzuri';
  static const String appSlug = 'tsuzuri';
  static const String appVersion = '0.1.0';
  static const String packageId = 'me.tsuzuri';
  static const String userAgent = 'tsuzuri/0.1.0';

  static const String simklClientId = String.fromEnvironment(
    'SIMKL_CLIENT_ID',
    defaultValue:
        '08eab29ed7846b2797fbe05ffb770ce957e1fa4c1e5e2fa0d9d795dad030f104',
  );
  static const String simklRedirectUri = 'me.tsuzuri://auth/simkl';
  static const String simklAuthorizeUrl =
      'https://api.simkl.com/oauth2/authorize';
  static const String simklTokenUrl = 'https://api.simkl.com/oauth2/token';
  static const String simklRevokeUrl = 'https://api.simkl.com/oauth2/revoke';
  static const String simklApiBase = 'https://api.simkl.com';
  static const String simklDataBase = 'https://data.simkl.in';
  static const String anilistEndpoint = 'https://graphql.anilist.co';
}
