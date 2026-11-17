import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_store.dart';

enum SavePhase { idle, saving, saved, error }

class SaveState {
  const SaveState(this.phase, {this.exclusive = false});
  final SavePhase phase;
  final bool exclusive;
}

class _SaveJob {
  _SaveJob(this.action, this.exclusive);
  final Future<void> Function() action;
  final bool exclusive;
  final Completer<bool> firstAttempt = Completer();
}

/// Owns and awaits every write. Failed jobs remain queued, in order, for Retry.
class SaveCoordinator {
  SaveCoordinator(this.store)
    : status = ValueNotifier(
        SaveState(store.recoveryRequired ? SavePhase.error : SavePhase.idle),
      );
  final LocalStore store;
  final ValueNotifier<SaveState> status;
  final Queue<_SaveJob> _jobs = Queue();
  Future<void>? _running;
  Future<bool>? _retrying;
  bool _disposed = false;
  bool get locked => _jobs.any((job) => job.exclusive);

  void checkEditable() {
    if (locked) throw const StorageFailure();
  }

  void _notify(SavePhase phase) {
    if (!_disposed) status.value = SaveState(phase, exclusive: locked);
  }

  Future<bool> save(Future<void> Function() action, {bool exclusive = false}) {
    final job = _SaveJob(action, exclusive);
    _jobs.add(job);
    if (exclusive) _notify(status.value.phase);
    if (_running == null && status.value.phase != SavePhase.error) _start();
    if (_running == null && !job.firstAttempt.isCompleted) {
      job.firstAttempt.complete(false);
    }
    return job.firstAttempt.future;
  }

  void _start() {
    _notify(SavePhase.saving);
    // Set the guard before invoking jobs (a job may synchronously enqueue).
    final done = Completer<void>();
    _running = done.future;
    _drain().then((_) {
      _running = null;
      if (_jobs.isNotEmpty && status.value.phase != SavePhase.error) _start();
      done.complete();
    });
  }

  Future<void> _drain() async {
    while (_jobs.isNotEmpty) {
      final job = _jobs.first;
      try {
        await job.action();
        _jobs.removeFirst();
        if (!job.firstAttempt.isCompleted) job.firstAttempt.complete(true);
      } catch (_) {
        _notify(SavePhase.error);
        for (final pending in _jobs) {
          if (!pending.firstAttempt.isCompleted) {
            pending.firstAttempt.complete(false);
          }
        }
        return;
      }
    }
    _notify(SavePhase.saved);
  }

  Future<void> flush() async {
    while (_running != null) {
      await _running;
    }
    if (_jobs.isNotEmpty || store.recoveryRequired) {
      throw const StorageFailure();
    }
  }

  Future<bool> retry() => _retrying ??= _retry().whenComplete(() {
    _retrying = null;
  });

  Future<bool> _retry() async {
    await _running;
    _notify(SavePhase.saving);
    try {
      await store.recover();
      if (store.recoveryRequired) throw const StorageFailure();
      _start();
      await flush();
      return true;
    } catch (_) {
      _notify(SavePhase.error);
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    status.dispose();
  }
}

final saveCoordinatorProvider = Provider<SaveCoordinator>((ref) {
  final coordinator = SaveCoordinator(ref.watch(localStoreProvider));
  ref.onDispose(coordinator.dispose);
  return coordinator;
});
