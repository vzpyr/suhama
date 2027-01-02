import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data_paths.dart';
import 'data_store.dart';

final dataStoreProvider = FutureProvider<DataStore>((ref) async {
  final Directory support = await getApplicationSupportDirectory();
  return DataStore(
    dataDir: SuhamaPaths.dataDir(support),
    deviceDir: SuhamaPaths.deviceDir(support),
    preferences: await SharedPreferences.getInstance(),
  );
});
