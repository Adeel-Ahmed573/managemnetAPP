import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:workmanager/workmanager.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../settings/data/repositories/sqlite_settings_repository.dart';

const String kWeeklyBackupTaskName = 'pubg_manager_weekly_backup';
const String kWeeklyBackupUniqueName = 'pubg_manager_weekly_backup_unique';

@pragma('vm:entry-point')
void backupWorkmanagerDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      // Use a dedicated SQLite connection (`singleInstance: false`) so closing
      // the background worker handle never closes the foreground UI database.
      final db = await AppDatabase.openDefault(singleInstance: false);
      final service = BackupService(db);
      final settings = await SqliteSettingsRepository(db).loadSettings();
      await service.runBackup(uploadToDrive: settings.googleDriveBackupEnabled);
      await db.close();
      return true;
    } catch (_) {
      return false;
    }
  });
}

class BackupResult {
  const BackupResult({
    required this.localFilePath,
    required this.uploadedToDrive,
    this.driveMessage,
  });

  final String localFilePath;
  final bool uploadedToDrive;
  final String? driveMessage;
}

class DriveBackupEntry {
  const DriveBackupEntry({
    required this.fileId,
    required this.name,
    this.modifiedTime,
    this.sizeBytes,
  });

  final String fileId;
  final String name;
  final DateTime? modifiedTime;
  final int? sizeBytes;
}

class _GoogleAuthHttpClient extends http.BaseClient {
  _GoogleAuthHttpClient(this._headers);

  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}

/// Manages local SQLite file backups, Google Drive appDataFolder sync,
/// offline retry queueing, weekly auto-backup, and safety-copy restore (Section 8).
class BackupService {
  BackupService(this._database);

  final AppDatabase _database;

  static const List<String> _driveScopes = [drive.DriveApi.driveAppdataScope];

  /// Creates a clean copy of the SQLite database file in [targetDirectory]
  /// (defaults to the app's local `backups/` folder).
  Future<File> createLocalBackup({String? targetDirectory}) async {
    if (_database.dbPath == inMemoryDatabasePath) {
      throw const BackupException(
        'Cannot back up an in-memory database directly.',
      );
    }

    // Flush WAL journal so the copied .db file is completely consistent.
    try {
      await _database.db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {}

    final sourceFile = File(_database.dbPath);
    if (!await sourceFile.exists()) {
      throw const BackupException('Database file not found on disk.');
    }

    final dir = targetDirectory != null
        ? Directory(targetDirectory)
        : Directory(
            p.join(
              (await getApplicationDocumentsDirectory()).path,
              'backups',
            ),
          );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final destPath = p.join(dir.path, 'pubg_manager_backup_$stamp.db');
    final copied = await sourceFile.copy(destPath);

    await SqliteSettingsRepository(_database)
        .setSingleValue(SettingKeys.lastBackupIso, AppDate.today().toIso());
    return copied;
  }

  /// Runs a local backup and optionally uploads to Google Drive appDataFolder.
  /// If Drive is unreachable, keeps the local copy and records it for later retry.
  Future<BackupResult> runBackup({
    bool uploadToDrive = false,
    String? customLocalDirectory,
  }) async {
    final localFile =
        await createLocalBackup(targetDirectory: customLocalDirectory);
    final settingsRepo = SqliteSettingsRepository(_database);

    if (!uploadToDrive) {
      return BackupResult(
        localFilePath: localFile.path,
        uploadedToDrive: false,
      );
    }

    try {
      await uploadFileToDrive(localFile);
      await settingsRepo.setSingleValue(
        SettingKeys.pendingDriveUploadPath,
        null,
      );
      return BackupResult(
        localFilePath: localFile.path,
        uploadedToDrive: true,
        driveMessage: 'Uploaded to Google Drive (App Data folder).',
      );
    } catch (e) {
      // Keep local backup and queue for retry when internet/Drive is reachable.
      await settingsRepo.setSingleValue(
        SettingKeys.pendingDriveUploadPath,
        localFile.path,
      );
      return BackupResult(
        localFilePath: localFile.path,
        uploadedToDrive: false,
        driveMessage:
            'Local backup saved. Drive upload queued for retry: $e',
      );
    }
  }

  /// Retries any queued Drive upload that failed while offline.
  Future<bool> retryPendingDriveUpload() async {
    final settingsRepo = SqliteSettingsRepository(_database);
    final settings = await settingsRepo.loadSettings();
    final pendingPath = settings.pendingDriveUploadPath;
    if (pendingPath == null || pendingPath.isEmpty) return false;

    final file = File(pendingPath);
    if (!await file.exists()) {
      await settingsRepo.setSingleValue(
        SettingKeys.pendingDriveUploadPath,
        null,
      );
      return false;
    }

    await uploadFileToDrive(file);
    await settingsRepo.setSingleValue(SettingKeys.pendingDriveUploadPath, null);
    return true;
  }

  /// Validates that [candidatePath] is a real PUBG Manager SQLite database file.
  Future<bool> validateBackupFile(
    String candidatePath, {
    DatabaseFactory? factory,
  }) async {
    final file = File(candidatePath);
    if (!await file.exists()) return false;
    final bytes = await file.openRead(0, 16).fold<List<int>>(
      <int>[],
      (prev, chunk) => [...prev, ...chunk],
    );
    if (bytes.length < 16) return false;
    final header = String.fromCharCodes(bytes.sublist(0, 15));
    if (header != 'SQLite format 3') return false;

    final dbFactory = factory ?? databaseFactory;
    Database? probe;
    try {
      probe = await dbFactory.openDatabase(
        candidatePath,
        options: OpenDatabaseOptions(readOnly: true),
      );
      final tables = await probe.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      );
      final names = tables.map((r) => r['name'] as String).toSet();
      return names.contains(DbTables.mobiles) &&
          names.contains(DbTables.accounts) &&
          names.contains(DbTables.appSettings);
    } catch (_) {
      return false;
    } finally {
      await probe?.close();
    }
  }

  /// Restores database from [backupFilePath].
  /// ALWAYS creates a safety copy of the current database first!
  /// Returns the path of the safety backup created before restoring.
  Future<String> restoreFromFile(
    String backupFilePath, {
    required String safetyDirectory,
    DatabaseFactory? factory,
  }) async {
    final valid = await validateBackupFile(backupFilePath, factory: factory);
    if (!valid) {
      throw const BackupException(
        'Selected file is not a valid PUBG Manager SQLite backup.',
      );
    }

    // 1. Mandatory safety copy of current database first
    final safetyFile = await createLocalBackup(targetDirectory: safetyDirectory);

    // 2. Replace active database file cleanly
    final targetPath = _database.dbPath;
    await _database.close();
    await File(backupFilePath).copy(targetPath);

    return safetyFile.path;
  }

  Future<void> configureWeeklyAutoBackup({required bool enabled}) async {
    await Workmanager().initialize(backupWorkmanagerDispatcher);
    if (enabled) {
      await Workmanager().registerPeriodicTask(
        kWeeklyBackupUniqueName,
        kWeeklyBackupTaskName,
        frequency: const Duration(days: 7),
        initialDelay: const Duration(days: 7),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } else {
      await Workmanager().cancelByUniqueName(kWeeklyBackupUniqueName);
    }
  }

  Future<drive.DriveApi> _getDriveApi({bool interactive = false}) async {
    final gsi = GoogleSignIn.instance;
    await gsi.initialize();

    GoogleSignInAccount? account =
        await gsi.attemptLightweightAuthentication();
    if (account == null && interactive) {
      account = await gsi.authenticate(scopeHint: _driveScopes);
    }
    if (account == null) {
      throw const BackupException(
        'Not signed in to Google Drive. Tap "Sign in to Google Drive" first.',
      );
    }

    final headers = await account.authorizationClient.authorizationHeaders(
      _driveScopes,
      promptIfNecessary: interactive,
    );
    if (headers == null) {
      throw const BackupException(
        'Google Drive permission was not granted.',
      );
    }

    return drive.DriveApi(_GoogleAuthHttpClient(headers));
  }

  Future<String> signInGoogleDrive() async {
    final gsi = GoogleSignIn.instance;
    await gsi.initialize();
    final account = await gsi.authenticate(scopeHint: _driveScopes);
    await account.authorizationClient.authorizeScopes(_driveScopes);
    return account.email;
  }

  Future<void> signOutGoogleDrive() async {
    final gsi = GoogleSignIn.instance;
    await gsi.initialize();
    await gsi.signOut();
  }

  Future<void> uploadFileToDrive(File localFile, {bool interactive = false}) async {
    final api = await _getDriveApi(interactive: interactive);
    final driveFile = drive.File()
      ..name = p.basename(localFile.path)
      ..parents = ['appDataFolder'];

    final media = drive.Media(
      localFile.openRead(),
      await localFile.length(),
    );
    await api.files.create(driveFile, uploadMedia: media);
  }

  Future<List<DriveBackupEntry>> listDriveBackups() async {
    final api = await _getDriveApi(interactive: true);
    final fileList = await api.files.list(
      spaces: 'appDataFolder',
      orderBy: 'modifiedTime desc',
      $fields: 'files(id, name, modifiedTime, size)',
    );
    final files = fileList.files ?? const <drive.File>[];
    return files
        .where((f) => f.id != null && f.name != null)
        .map(
          (f) => DriveBackupEntry(
            fileId: f.id!,
            name: f.name!,
            modifiedTime: f.modifiedTime,
            sizeBytes: f.size == null ? null : int.tryParse(f.size!),
          ),
        )
        .toList();
  }

  Future<File> downloadDriveBackup(DriveBackupEntry entry) async {
    final api = await _getDriveApi(interactive: true);
    final response = await api.files.get(
      entry.fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    );
    if (response is! drive.Media) {
      throw const BackupException('Unexpected response from Google Drive.');
    }
    final tempDir = await getTemporaryDirectory();
    final outFile = File(p.join(tempDir.path, entry.name));
    final sink = outFile.openWrite();
    await sink.addStream(response.stream);
    await sink.close();
    return outFile;
  }
}
