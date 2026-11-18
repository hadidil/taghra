import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/planning_clock.dart';

class PlanningRefresh extends ConsumerStatefulWidget {
  const PlanningRefresh({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PlanningRefresh> createState() => _PlanningRefreshState();
}

class _PlanningRefreshState extends ConsumerState<PlanningRefresh> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => ref.invalidate(planningTimeProvider),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
