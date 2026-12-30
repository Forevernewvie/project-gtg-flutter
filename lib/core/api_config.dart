import 'package:flutter/foundation.dart';

/// Runtime API configuration injected via `--dart-define=GTG_API_BASE_URL=...`.
///
/// Defaults to empty (disabled) so builds without a configured backend safely
/// skip remote update checks.
abstract final class ApiConfig {
  static const String baseUrl = String.fromEnvironment('GTG_API_BASE_URL');

  static bool get isConfigured => parseBaseUri(baseUrl) != null;

  static Uri? parseBaseUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;

    final isHttps = uri.scheme == 'https';
    final isLocalHttp =
        kDebugMode &&
        uri.scheme == 'http' &&
        (uri.host == 'localhost' ||
            uri.host == '127.0.0.1' ||
            uri.host == '10.0.2.2');

    if (!isHttps && !isLocalHttp) return null;
    return uri;
  }

  static Uri? buildUri(
    String path, {
    String? baseUrlOverride,
    Map<String, String>? queryParameters,
  }) {
    final base = parseBaseUri(baseUrlOverride ?? baseUrl);
    if (base == null) return null;

    final normalizedBasePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    final normalizedPath = path.startsWith('/') ? path : '/$path';

    return base.replace(
      path: '$normalizedBasePath$normalizedPath',
      queryParameters: queryParameters,
    );
  }
}
