import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/notifications/notification_scheduler.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../data/services/backup_service.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;
  String? _statusMessage;
  String? _signedInEmail;
  List<DriveBackupEntry> _driveBackups = const [];

  BackupService _service() => BackupService(ref.read(appDatabaseProvider));

  Future<void> _backupNow({required bool uploadToDrive}) async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final result = await _service().runBackup(uploadToDrive: uploadToDrive);
      ref.invalidate(settingsProvider);
      if (!mounted) return;
      setState(() {
        _statusMessage = result.driveMessage ??
            'Local backup saved to:\n${result.localFilePath}';
      });
    } catch (e) {
      if (mounted) setState(() => _statusMessage = 'Backup failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveToPickedFolder() async {
    setState(() => _busy = true);
    try {
      final file = await _service().createLocalBackup();
      final bytes = await file.readAsBytes();
      final savedUri = await FilePicker.saveFile(
        fileName: p.basename(file.path),
        bytes: bytes,
        dialogTitle: 'Save PUBG Manager Backup',
      );
      ref.invalidate(settingsProvider);
      if (mounted) {
        setState(() {
          _statusMessage = savedUri == null
              ? 'Save cancelled (local backup kept at ${file.path}).'
              : 'Saved backup to:\n$savedUri';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _statusMessage = 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareBackup() async {
    setState(() => _busy = true);
    try {
      final file = await _service().createLocalBackup();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'PUBG Manager SQLite Database Backup',
        ),
      );
      if (mounted) {
        setState(() => _statusMessage = 'Backup shared successfully.');
      }
    } catch (e) {
      if (mounted) setState(() => _statusMessage = 'Share failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreFromLocalFile() async {
    final picked = await FilePicker.pickFile(
      type: FileType.any,
    );
    if (picked == null || picked.path == null || !mounted) return;
    await _confirmAndRestore(picked.path!, label: picked.name);
  }

  Future<void> _confirmAndRestore(
    String backupPath, {
    required String label,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Database?'),
        content: Text(
          'Restoring "$label" replaces the active database.\n\n'
          'A safety backup of your current database will be saved automatically first. '
          'Restart the app after restore completes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Make Safety Copy & Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final safetyPath = await _service().restoreFromFile(
        backupPath,
        safetyDirectory: p.join(docsDir.path, 'safety_backups'),
      );
      if (mounted) {
        setState(() {
          _statusMessage =
              'Database restored! Safety copy saved at:\n$safetyPath\n\nPlease restart the app.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _statusMessage = 'Restore failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInDrive() async {
    setState(() => _busy = true);
    try {
      final email = await _service().signInGoogleDrive();
      final list = await _service().listDriveBackups();
      if (mounted) {
        setState(() {
          _signedInEmail = email;
          _driveBackups = list;
          _statusMessage = 'Signed in to Google Drive as $email';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Google Drive sign-in error: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults();

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_statusMessage != null) ...[
            Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_statusMessage!),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Local SQLite Backup',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Last backup: ${settings.lastBackupIso ?? 'Never'}'
                    '${settings.pendingDriveUploadPath != null ? '\nPending Drive retry queued' : ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _backupNow(
                                  uploadToDrive:
                                      settings.googleDriveBackupEnabled,
                                ),
                        icon: const Icon(Icons.backup_outlined, size: 18),
                        label: const Text('Backup Now'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _saveToPickedFolder,
                        icon: const Icon(Icons.folder_outlined, size: 18),
                        label: const Text('Save to Folder'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _shareBackup,
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Share File'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _restoreFromLocalFile,
                        icon: const Icon(Icons.restore, size: 18),
                        label: const Text('Restore Local File'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Google Drive (App Data Folder)',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _signedInEmail == null
                        ? 'Internet is used only during upload/restore. If Drive is unreachable, backups remain saved locally and retry later.'
                        : 'Signed in as $_signedInEmail',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : _signInDrive,
                        icon: const Icon(Icons.cloud_outlined, size: 18),
                        label: Text(
                          _signedInEmail == null
                              ? 'Sign in to Google Drive'
                              : 'Refresh Drive Backups',
                        ),
                      ),
                      if (settings.pendingDriveUploadPath != null)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  try {
                                    await _service().retryPendingDriveUpload();
                                    ref.invalidate(settingsProvider);
                                    if (mounted) {
                                      setState(() => _statusMessage =
                                          'Pending backup uploaded to Drive.');
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      setState(
                                          () => _statusMessage = 'Retry failed: $e');
                                    }
                                  } finally {
                                    if (mounted) setState(() => _busy = false);
                                  }
                                },
                          child: const Text('Retry Pending Upload'),
                        ),
                    ],
                  ),
                  if (_driveBackups.isNotEmpty) ...[
                    const Divider(height: 20),
                    for (final entry in _driveBackups)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.name),
                        subtitle: Text(
                          entry.modifiedTime?.toLocal().toString() ?? '',
                        ),
                        trailing: TextButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  try {
                                    final downloaded = await _service()
                                        .downloadDriveBackup(entry);
                                    if (mounted) {
                                      setState(() => _busy = false);
                                      await _confirmAndRestore(
                                        downloaded.path,
                                        label: entry.name,
                                      );
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      setState(() {
                                        _busy = false;
                                        _statusMessage = 'Download failed: $e';
                                      });
                                    }
                                  }
                                },
                          child: const Text('Restore'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Offline Reminder Schedule',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Reschedule local notifications after granting Android 13+ notification and exact-alarm permissions.',
                  ),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            try {
                              final scheduler = NotificationScheduler();
                              await scheduler.requestPermissions();
                              final count = await scheduler.rescheduleAll(
                                database: ref.read(appDatabaseProvider),
                                settings: settings,
                              );
                              if (mounted) {
                                setState(() => _statusMessage =
                                    'Scheduled $count local offline reminder(s).');
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() => _statusMessage =
                                    'Notification schedule error: $e');
                              }
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: const Text('Request Permissions & Reschedule Alerts'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
