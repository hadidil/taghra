import 'package:flutter_riverpod/flutter_riverpod.dart';

final planningClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final planningTimeProvider = Provider.autoDispose<DateTime>(
  (ref) => ref.watch(planningClockProvider)(),
);
