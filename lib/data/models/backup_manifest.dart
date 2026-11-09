/// Manifest embedded at the root of every `.gotitbackup` archive.
class BackupManifest {
  static const String formatName = 'gotit-backup';
  static const int formatVersion = 1;

  final int schemaVersion;
  final String appVersion;
  final int createdAt;
  final String databaseSha256;
  final int bookCount;
  final int questionCount;

  const BackupManifest({
    required this.schemaVersion,
    required this.appVersion,
    required this.createdAt,
    required this.databaseSha256,
    required this.bookCount,
    required this.questionCount,
  });

  Map<String, dynamic> toJson() => {
    'format': formatName,
    'version': formatVersion,
    'schemaVersion': schemaVersion,
    'appVersion': appVersion,
    'createdAt': createdAt,
    'databaseSha256': databaseSha256,
    'bookCount': bookCount,
    'questionCount': questionCount,
  };

  factory BackupManifest.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Backup manifest must be a JSON object.');
    }
    final map = Map<String, dynamic>.from(value);
    if (map['format'] != formatName) {
      throw const FormatException('Not a GotIt backup archive.');
    }
    if (map['version'] != formatVersion) {
      throw FormatException(
        'Unsupported backup format version ${map['version']}. '
        'This build reads version $formatVersion only.',
      );
    }
    final schemaVersion = map['schemaVersion'];
    if (schemaVersion is! int) {
      throw const FormatException('Backup manifest is missing schemaVersion.');
    }
    final digest = map['databaseSha256'];
    if (digest is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw const FormatException(
        'Backup manifest has an invalid database digest.',
      );
    }
    final appVersion = map['appVersion'];
    if (appVersion is! String || appVersion.isEmpty) {
      throw const FormatException('Backup manifest is missing appVersion.');
    }
    return BackupManifest(
      schemaVersion: schemaVersion,
      appVersion: appVersion,
      createdAt: map['createdAt'] is int ? map['createdAt'] as int : 0,
      databaseSha256: digest,
      bookCount: map['bookCount'] is int ? map['bookCount'] as int : 0,
      questionCount: map['questionCount'] is int
          ? map['questionCount'] as int
          : 0,
    );
  }
}
