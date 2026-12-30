final class AppUpdateInfo {
  const AppUpdateInfo({
    required this.updateRequired,
    required this.updateType,
    required this.latestVersionCode,
    required this.latestVersionName,
    required this.title,
    required this.message,
    required this.storeUrl,
    required this.maintenanceActive,
    required this.maintenanceMessage,
    this.isPlayManaged = false,
    this.isDownloaded = false,
    this.flexibleAllowed = false,
    this.immediateAllowed = false,
  });

  final bool updateRequired;
  final String updateType; // 'FORCE', 'OPTIONAL', 'NONE'
  final int latestVersionCode;
  final String latestVersionName;
  final String title;
  final String message;
  final String storeUrl;
  final bool maintenanceActive;
  final String maintenanceMessage;
  final bool isPlayManaged;
  final bool isDownloaded;
  final bool flexibleAllowed;
  final bool immediateAllowed;

  static AppUpdateInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.map((key, value) => MapEntry('$key', value));
    final latestVersion = map['latestVersion'] is Map
        ? map['latestVersion'] as Map<Object?, Object?>
        : null;
    final maintenance = map['maintenance'] is Map
        ? map['maintenance'] as Map<Object?, Object?>
        : null;

    return AppUpdateInfo(
      updateRequired: _readBool(map['updateRequired']),
      updateType: '${map['updateType'] ?? 'NONE'}',
      latestVersionCode: _readInt(latestVersion?['code']),
      latestVersionName: '${latestVersion?['name'] ?? ''}',
      title: '${map['title'] ?? ''}',
      message: '${map['message'] ?? ''}',
      storeUrl: '${map['storeUrl'] ?? ''}',
      maintenanceActive: _readBool(maintenance?['isActive']),
      maintenanceMessage: '${maintenance?['message'] ?? ''}',
    );
  }

  /// Parses the static hosted `docs/version.json` schema (`android` / `ios` entries).
  ///
  /// Returns `null` when malformed or when `latestVersionCode <= currentVersionCode`.
  static AppUpdateInfo? fromHostedManifestJson(
    Object? raw, {
    required bool isIos,
    required int currentVersionCode,
  }) {
    if (raw is! Map) return null;
    final key = isIos ? 'ios' : 'android';
    final entryRaw = raw[key];
    if (entryRaw is! Map) return null;
    final entry = entryRaw.map((k, v) => MapEntry('$k', v));

    final latestCode = _readInt(entry['latestVersionCode']);
    if (latestCode <= currentVersionCode) return null;

    final forceUpdate = _readBool(entry['forceUpdate']);
    return AppUpdateInfo(
      updateRequired: true,
      updateType: forceUpdate ? 'FORCE' : 'OPTIONAL',
      latestVersionCode: latestCode,
      latestVersionName: '${entry['latestVersionName'] ?? ''}'.trim(),
      title: '',
      message: '${entry['message'] ?? ''}'.trim(),
      storeUrl: '${entry['storeUrl'] ?? ''}'.trim(),
      maintenanceActive: false,
      maintenanceMessage: '',
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }

  static bool _readBool(Object? value) {
    if (value is bool) return value;
    return '$value'.toLowerCase() == 'true';
  }
}
