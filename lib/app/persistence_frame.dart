import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_store.dart';
import '../data/save_coordinator.dart';

/// Always-visible acknowledgement/recovery UI, including after route changes.
class PersistenceFrame extends ConsumerWidget {
  const PersistenceFrame({
    super.key,
    required this.child,
    required this.onHistory,
  });
  final Widget child;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coordinator = ref.watch(saveCoordinatorProvider);
    final store = ref.watch(localStoreProvider);
    return ValueListenableBuilder(
      valueListenable: store.recoveryChanges,
      builder: (context, _, _) => ValueListenableBuilder<SaveState>(
        valueListenable: coordinator.status,
        builder: (context, save, _) {
          final damaged = store.corruptKeys.isNotEmpty;
          final message = damaged
              ? 'Some saved data needs recovery. Original records are retained; affected data cannot be overwritten.'
              : switch (save.phase) {
                  SavePhase.saving => 'Saving on this device…',
                  SavePhase.saved => 'Saved on this device',
                  SavePhase.error => 'Could not save. Keep the app open and retry. Unsaved edits are in memory.',
                  SavePhase.idle =>
                    store.recoveredPendingWrite
                        ? 'An interrupted save was recovered.'
                        : 'Local storage ready',
                };
          return Column(
            children: [
              Material(
                color: damaged || save.phase == SavePhase.error
                    ? Theme.of(context).colorScheme.errorContainer
                    : Theme.of(context).colorScheme.surfaceContainer,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        if (save.phase == SavePhase.saving)
                          const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            message,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        if (damaged)
                          TextButton(
                            onPressed: () => _showRecovery(context, store),
                            child: const Text('Review'),
                          )
                        else if (save.phase == SavePhase.error)
                          TextButton(
                            onPressed: coordinator.retry,
                            child: const Text('Retry'),
                          )
                        else if (store.recoveredPendingWrite)
                          TextButton(
                            onPressed: onHistory,
                            child: const Text('History'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: AbsorbPointer(absorbing: save.exclusive, child: child),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showRecovery(BuildContext context, LocalStore store) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Saved data needs recovery'),
        content: SingleChildScrollView(
          child: Text(
            'Affected records: ${store.corruptKeys.join(', ')}.\n\n'
            'The original saved values have been retained. Readable records are shown '
            'where possible, but affected collections are protected from replacement. '
            'Restore or repair the original data from a trusted backup before editing '
            'these collections. No records have been automatically deleted.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
