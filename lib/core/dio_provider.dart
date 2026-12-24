import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'network.dart';

final dioProvider = Provider<Dio>((ref) {
  return createAppDio();
});
