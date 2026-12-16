import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/cloud_grocery_repository.dart';
import 'account_providers.dart';

class CloudAccountPanel extends ConsumerStatefulWidget {
  const CloudAccountPanel({super.key});

  @override
  ConsumerState<CloudAccountPanel> createState() => _CloudAccountPanelState();
}

class _CloudAccountPanelState extends ConsumerState<CloudAccountPanel> {
  bool _busy = false;
  String? _message;

  Future<void> _queue(PrivacyRequestKind kind) async {
    final repository = ref.read(cloudHouseholdProvider);
    if (repository == null || _busy) return;
    final export = kind == PrivacyRequestKind.export;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          export ? 'Request account data export?' : 'Request account deletion?',
        ),
        content: Text(
          export
              ? 'This queues an export request for your cloud account. Grocery data '
                    'stored on this device stays here.'
              : 'This queues a deletion request for review. Your local groceries '
                    'stay on this device. Shared cloud households require ownership review.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Queue request'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _message = null;
      _busy = true;
    });
    try {
      await repository.queuePrivacyRequest(kind);
      if (mounted) {
        ref.invalidate(cloudPrivacyRequestsProvider);
        setState(() => _message = 'Request queued for review.');
      }
    } on CloudFailure catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _status(PrivacyRequestStatus status) => switch (status) {
    PrivacyRequestStatus.queued => 'Queued',
    PrivacyRequestStatus.inProgress => 'In review',
    PrivacyRequestStatus.completed => 'Completed',
    PrivacyRequestStatus.declined => 'Declined',
  };

  @override
  Widget build(BuildContext context) {
    final households = ref.watch(cloudMembershipsProvider);
    final selected = ref.watch(selectedCloudHouseholdProvider);
    final requests = ref.watch(cloudPrivacyRequestsProvider);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Cloud household', style: textTheme.titleMedium),
        households.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => _retry(
            'Could not load cloud households.',
            () => ref.invalidate(cloudMembershipsProvider),
          ),
          data: (memberships) => selected == null
              ? const Text('No cloud household found for this account.')
              : memberships.length == 1
              ? Text('${selected.name} (${selected.role})')
              : Row(
                  children: [
                    Expanded(
                      child: Text('${selected.name} (${selected.role})'),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Select cloud household',
                      initialValue: selected.id,
                      onSelected: ref
                          .read(cloudHouseholdSelectionProvider.notifier)
                          .select,
                      itemBuilder: (context) => [
                        for (final household in memberships)
                          PopupMenuItem(
                            value: household.id,
                            child: Text(
                              '${household.name} (${household.role})',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 20),
        Text('Cloud account privacy', style: textTheme.titleMedium),
        const Text(
          'Requests are queued for review. Your device workspace stays separate.',
        ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: _busy ? null : () => _queue(PrivacyRequestKind.export),
              child: const Text('Request data export'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _queue(PrivacyRequestKind.delete),
              child: const Text('Request account deletion'),
            ),
          ],
        ),
        if (_message != null)
          Semantics(liveRegion: true, child: Text(_message!)),
        requests.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => _retry(
            'Could not load privacy requests.',
            () => ref.invalidate(cloudPrivacyRequestsProvider),
          ),
          data: (rows) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final request in rows.take(4))
                Text(
                  '${request.kind == PrivacyRequestKind.export ? 'Data export' : 'Account deletion'}'
                  ' · ${_status(request.status)} · '
                  '${MaterialLocalizations.of(context).formatCompactDate(request.requestedAt.toLocal())}',
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _retry(String message, VoidCallback retry) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(message),
      TextButton(onPressed: retry, child: const Text('Try again')),
    ],
  );
}
