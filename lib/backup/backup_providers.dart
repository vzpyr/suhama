import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../extensions/extension_providers.dart';
import '../extensions/extension_repo_providers.dart';
import '../history/history_providers.dart';
import '../library/library_providers.dart';
import 'backup_service.dart';

final backupServiceProvider = FutureProvider<BackupService>((ref) async {
  return BackupService(
    libraryStorage: await ref.watch(libraryStorageProvider.future),
    historyStorage: await ref.watch(historyStorageProvider.future),
    extensionStorage: await ref.watch(extensionStorageProvider.future),
    extensionRepoStorage: await ref.watch(extensionRepoStorageProvider.future),
    preferences: await SharedPreferences.getInstance(),
  );
});
