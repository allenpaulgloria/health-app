import 'dart:convert';
import 'dart:io';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:workmanager/workmanager.dart';
import '../data/db/app_database.dart';

const String autoBackupTaskName = 'vitallog_daily_drive_backup';

@pragma('vm:entry-point')
void backupWorkmanagerDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == autoBackupTaskName) {
      try {
        final db = AppDatabase();
        final backup = BackupService(db);
        await backup.initializeGoogleSignIn();
        if (backup.isSignedIn) {
          await backup.backupToGoogleDrive();
        }
      } catch (e) {
        debugPrint('Background Drive backup skipped: $e');
      }
    }
    return true;
  });
}

class DriveBackupEntry {
  final String fileId;
  final String name;
  final DateTime? modifiedTime;
  final int sizeBytes;

  const DriveBackupEntry({
    required this.fileId,
    required this.name,
    this.modifiedTime,
    this.sizeBytes = 0,
  });
}

class BackupService {
  static const String driveFolderName = 'HealthTracker Backups';
  static const int maxRetainedBackups = 15;
  static const List<String> _scopes = [drive.DriveApi.driveFileScope];

  final AppDatabase _db;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  GoogleSignInAccount? _currentUser;
  bool _initialized = false;

  BackupService(this._db);

  GoogleSignInAccount? get currentUser => _currentUser;
  bool get isSignedIn => _currentUser != null;

  Future<void> initializeGoogleSignIn() async {
    if (_initialized) return;
    try {
      await _googleSignIn.initialize();
      _googleSignIn.authenticationEvents.listen((event) {
        if (event is GoogleSignInAuthenticationEventSignIn) {
          _currentUser = event.user;
        } else if (event is GoogleSignInAuthenticationEventSignOut) {
          _currentUser = null;
        }
      });
      _currentUser = await _googleSignIn.attemptLightweightAuthentication();
      _initialized = true;
    } catch (e) {
      debugPrint('Google Sign-In init note: $e');
    }
  }

  Future<GoogleSignInAccount?> signInGoogle() async {
    await initializeGoogleSignIn();
    final account = await _googleSignIn.authenticate(scopeHint: _scopes);
    _currentUser = account;
    return account;
  }

  Future<void> signOutGoogle() async {
    await _googleSignIn.signOut();
    _currentUser = null;
  }

  Future<drive.DriveApi> _getDriveApi() async {
    final user = _currentUser;
    if (user == null) {
      throw StateError('Sign in with Google first to use Google Drive backup.');
    }
    final authz = await user.authorizationClient.authorizeScopes(_scopes);
    final authClient = authz.authClient(scopes: _scopes);
    return drive.DriveApi(authClient);
  }

  String _timestampedFileName() {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return 'vitallog_backup_$stamp.json';
  }

  // ---- Local File Backup / Restore ----
  Future<File> writeLocalBackupFile({String? prefix}) async {
    final dir = await getApplicationDocumentsDirectory();
    final backupsDir = Directory(p.join(dir.path, 'backups'));
    if (!await backupsDir.exists()) {
      await backupsDir.create(recursive: true);
    }
    final snapshot = await _db.exportFullSnapshot();
    final name = prefix != null
        ? '${prefix}_${_timestampedFileName()}'
        : _timestampedFileName();
    final file = File(p.join(backupsDir.path, name));
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(snapshot),
    );
    return file;
  }

  Future<File> exportAndShareLocalBackup() async {
    final file = await writeLocalBackupFile();
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/json')],
      subject: 'VitalLog Health Backup',
    );
    return file;
  }

  Future<bool> importFromLocalFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.isEmpty) return false;
    final path = result.files.single.path;
    if (path == null) return false;

    final raw = await File(path).readAsString();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    // Always take a local safety copy before overwriting
    await writeLocalBackupFile(prefix: 'pre_restore');
    await _db.restoreFullSnapshot(decoded);
    return true;
  }

  // ---- Google Drive Visible Folder Backup / Restore ----
  Future<String> _ensureDriveFolder(drive.DriveApi api) async {
    final existing = await api.files.list(
      q: "name = '$driveFolderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
      spaces: 'drive',
      $fields: 'files(id, name)',
    );
    if (existing.files != null && existing.files!.isNotEmpty) {
      return existing.files!.first.id!;
    }
    final folder = drive.File()
      ..name = driveFolderName
      ..mimeType = 'application/vnd.google-apps.folder';
    final created = await api.files.create(folder, $fields: 'id');
    return created.id!;
  }

  Future<DriveBackupEntry> backupToGoogleDrive() async {
    final api = await _getDriveApi();
    final folderId = await _ensureDriveFolder(api);
    final snapshot = await _db.exportFullSnapshot();
    final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(snapshot));
    final fileName = _timestampedFileName();

    final driveFile = drive.File()
      ..name = fileName
      ..parents = [folderId]
      ..mimeType = 'application/json';

    final media = drive.Media(Stream.value(bytes), bytes.length);
    final uploaded = await api.files.create(
      driveFile,
      uploadMedia: media,
      $fields: 'id, name, modifiedTime, size',
    );

    // Update last backup timestamp in settings
    final currentSettings = await _db.getSettings();
    await _db.saveSettings(
      currentSettings.copyWith(lastBackupAt: DateTime.now()),
    );

    // Keep Drive folder tidy by pruning oldest backups beyond retention cap
    await _pruneOldBackups(api, folderId);

    return DriveBackupEntry(
      fileId: uploaded.id!,
      name: uploaded.name ?? fileName,
      modifiedTime: uploaded.modifiedTime,
      sizeBytes: int.tryParse(uploaded.size ?? '') ?? bytes.length,
    );
  }

  Future<void> _pruneOldBackups(drive.DriveApi api, String folderId) async {
    try {
      final list = await api.files.list(
        q: "'$folderId' in parents and trashed = false",
        orderBy: 'modifiedTime desc',
        pageSize: 50,
        $fields: 'files(id)',
      );
      final files = list.files ?? const [];
      if (files.length <= maxRetainedBackups) return;
      for (final extra in files.skip(maxRetainedBackups)) {
        if (extra.id != null) {
          await api.files.delete(extra.id!);
        }
      }
    } catch (e) {
      debugPrint('Prune old backups skipped: $e');
    }
  }

  Future<List<DriveBackupEntry>> listDriveBackups() async {
    final api = await _getDriveApi();
    final folderId = await _ensureDriveFolder(api);
    final list = await api.files.list(
      q: "'$folderId' in parents and trashed = false",
      orderBy: 'modifiedTime desc',
      pageSize: 25,
      $fields: 'files(id, name, modifiedTime, size)',
    );
    final files = list.files ?? const [];
    return files
        .where((f) => f.id != null)
        .map(
          (f) => DriveBackupEntry(
            fileId: f.id!,
            name: f.name ?? 'Backup',
            modifiedTime: f.modifiedTime?.toLocal(),
            sizeBytes: int.tryParse(f.size ?? '') ?? 0,
          ),
        )
        .toList();
  }

  Future<void> restoreFromDriveBackup(String fileId) async {
    final api = await _getDriveApi();
    final response = await api.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    );
    if (response is! drive.Media) {
      throw Exception('Failed to download backup file from Google Drive.');
    }
    final bytes = <int>[];
    await for (final chunk in response.stream) {
      bytes.addAll(chunk);
    }
    final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    // Always create a local safety snapshot before overwriting local data
    await writeLocalBackupFile(prefix: 'pre_restore');
    await _db.restoreFullSnapshot(decoded);
  }

  // ---- Scheduled Wi-Fi Auto-Backup ----
  Future<void> configureAutoBackup(bool enabled) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      if (enabled) {
        await Workmanager().registerPeriodicTask(
          autoBackupTaskName,
          autoBackupTaskName,
          frequency: const Duration(hours: 24),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
          constraints: Constraints(
            networkType: NetworkType.unmetered, // Wi-Fi only
            requiresBatteryNotLow: true,
          ),
        );
      } else {
        await Workmanager().cancelByUniqueName(autoBackupTaskName);
      }
    } catch (e) {
      debugPrint('Workmanager config note: $e');
    }
  }
}
