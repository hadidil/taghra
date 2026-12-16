import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/planning_refresh.dart';
import '../../app/taghra_icons.dart';
import '../../core/format.dart';
import '../../core/money.dart';
import '../../data/local_store.dart';
import '../../data/product_catalog.dart';
import '../../domain/budget.dart';
import '../../domain/budget_mode.dart';
import '../../domain/budget_proposal.dart';
import '../../domain/product.dart';
import '../cart/cart_provider.dart';
import '../profile/profile_providers.dart';
import '../shopping/shopping_providers.dart';
import 'budget_providers.dart';
import 'price_entry_sheet.dart';
import 'price_evidence.dart';

class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(budgetSummaryProvider);
    final proposals = ref.watch(budgetProposalsProvider);
    final catalog = ref.watch(productCatalogProvider);
    final purchase = ref.watch(purchaseHistoryProvider).lastOrNull;
    final trip = ref.watch(activeTripProvider);
    final tripSpend = trip?.spent;
    final purchaseSpend = purchase?.spent;
    final city = ref.watch(priceCityProvider);
    final title = Theme.of(context).textTheme.titleMedium;

    return PlanningRefresh(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Grocery budget'),
          actions: [
            IconButton(
              tooltip: 'Shopping history',
              icon: const Icon(TaghraIcons.history),
              onPressed: () => context.push('/expenses/history'),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(summary.mode.label),
                subtitle: Text(
                  [
                    if (summary.mode == BudgetMode.fixed)
                      'Limit ${summary.budget}',
                    city ?? 'Shopping city unknown',
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => const _BudgetSettings(),
                ),
              ),
            ),
            Card(
              child: ListTile(
                title: Text(budgetStatusLabel(summary)),
                subtitle: Text(budgetEvidenceText(summary)),
              ),
            ),
            if (summary.hasCompleteEvidence &&
                summary.observedLow != summary.observedHigh)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'The range combines dated offers across shops. Availability and travel costs may vary.',
                ),
              ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => context.push('/shop/cart'),
                  icon: const Icon(Icons.shopping_cart_outlined),
                  label: const Text('Open cart'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _recordPrice(context, catalog.products),
                  icon: const Icon(Icons.add),
                  label: const Text('Record a price'),
                ),
              ],
            ),
            if (proposals.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Suggested adjustments', style: title),
              for (final proposal in proposals)
                Card(
                  child: ListTile(
                    title: Text(proposal.kind.label),
                    subtitle: Text(
                      proposal.beforeLine == null
                          ? proposal.reason
                          : catalog
                                .byId(proposal.beforeLine!.item.productId)
                                .name,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _review(context, ref, proposal, catalog),
                  ),
                ),
            ],
            if (summary.lines.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Price evidence by item', style: title),
              for (final line in summary.lines)
                Card(
                  child: ExpansionTile(
                    title: Text(catalog.byId(line.item.productId).name),
                    subtitle: Text(
                      line.grade == PriceGrade.confirmed
                          ? '${line.cost}'
                          : 'Review price evidence',
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lineEvidenceText(line)),
                      if (line.offers.length > 1)
                        for (final offer in line.offers)
                          Text(
                            '${offer.cost} at ${offer.observation.store} for ${offer.purchasable.format()} · ${formatDate(offer.observation.observedAt)}.',
                          ),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (!catalog.byId(line.item.productId).isUnavailable)
                            TextButton(
                              onPressed: () => showPriceEntrySheet(
                                context,
                                catalog.byId(line.item.productId),
                                line.item,
                              ),
                              child: const Text('Record price'),
                            ),
                          if (line.item.priceQuoteKey != null)
                            TextButton(
                              onPressed: () => _saveChange(
                                context,
                                () => ref
                                    .read(cartProvider.notifier)
                                    .clearBudgetPriceChoice(line.item),
                              ),
                              child: const Text('Clear selected offer'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 16),
            Text('Planned and actual spending', style: title),
            if (trip != null)
              Card(
                child: ListTile(
                  title: const Text('Active trip'),
                  subtitle: Text(
                    [
                      _planned(trip.plannedCost),
                      if (tripSpend == null)
                        'Recorded costs are too large to total.'
                      else if (trip.hasAnyPrice)
                        'Entered so far: $tripSpend.'
                      else
                        'No amounts entered yet.',
                    ].join(' '),
                  ),
                  onTap: () => context.push('/shop/trip'),
                ),
              ),
            if (purchase != null)
              Card(
                child: ListTile(
                  title: Text(
                    'Latest confirmed purchase · ${formatDate(purchase.completedAt)}',
                  ),
                  subtitle: Text(
                    [
                      _planned(purchase.plannedCost),
                      if (purchase.itemsWithoutPrice == purchase.items.length)
                        'Actual spending unknown.'
                      else if (purchaseSpend == null)
                        'Recorded costs are too large to total.'
                      else if (purchase.itemsWithoutPrice > 0)
                        'Recorded actual subtotal: $purchaseSpend. ${purchase.itemsWithoutPrice} purchased items have no amount paid.'
                      else
                        'Actual paid: $purchaseSpend.',
                      if (purchase.notBoughtProductIds.isNotEmpty)
                        '${purchase.notBoughtProductIds.length} planned items were left out.',
                    ].join(' '),
                  ),
                  onTap: () => context.push('/shop/history'),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'Confirmed purchase costs appear here after you finish a trip.',
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _planned(Money? plan) => plan == null
      ? 'Full planned cost unavailable.'
      : 'Planned at trip start: $plan.';

  Future<void> _recordPrice(
    BuildContext context,
    Iterable<Product> products,
  ) async {
    final product = await showSearch<Product?>(
      context: context,
      delegate: _PriceProductSearch(products),
    );
    if (context.mounted && product != null) {
      await showPriceEntrySheet(context, product);
    }
  }

  Future<void> _review(
    BuildContext context,
    WidgetRef ref,
    BudgetProposal proposal,
    ProductCatalog catalog,
  ) async {
    final before = proposal.beforeLine;
    final after = proposal.afterLine;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(proposal.kind.label),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(proposal.reason),
            const SizedBox(height: 12),
            if (before != null && after != null) ...[
              Text(
                'Before · ${catalog.byId(before.item.productId).name}, ${before.item.quantityLabel}.',
              ),
              Text(lineEvidenceText(before)),
              const SizedBox(height: 8),
              Text(
                'After · ${catalog.byId(after.item.productId).name}, ${after.item.quantityLabel}.',
              ),
              Text(lineEvidenceText(after)),
              const SizedBox(height: 12),
            ],
            if (proposal.kind == BudgetProposalKind.raiseLimit)
              Text(
                'Fixed limit changes from ${proposal.before.budget} to ${proposal.after.budget}.',
              ),
            Text('Before · ${budgetEvidenceText(proposal.before)}'),
            Text('After · ${budgetEvidenceText(proposal.after)}'),
            Text(budgetStatusLabel(proposal.after)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              proposal.kind == BudgetProposalKind.keep
                  ? 'Keep choices'
                  : 'Approve change',
            ),
          ),
        ],
      ),
    );
    if (!context.mounted ||
        approved != true ||
        proposal.kind == BudgetProposalKind.keep) {
      return;
    }
    await _saveChange(
      context,
      () => ref.read(approveBudgetProposalProvider)(proposal),
    );
  }
}

Future<void> _saveChange(
  BuildContext context,
  Future<bool> Function() save,
) async {
  String message;
  try {
    message = await save()
        ? 'Budget choice saved.'
        : 'Use Retry in the save banner.';
  } on FormatException catch (error) {
    message = error.message;
  } on StorageFailure catch (error) {
    message = error.toString();
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _BudgetSettings extends ConsumerStatefulWidget {
  const _BudgetSettings();

  @override
  ConsumerState<_BudgetSettings> createState() => _BudgetSettingsState();
}

class _BudgetSettingsState extends ConsumerState<_BudgetSettings> {
  late BudgetMode _mode;
  late TextEditingController _limit;
  late TextEditingController _city;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(profileProvider);
    _mode = profile.budgetMode;
    _limit = TextEditingController(
      text: profile.budget.toString().replaceAll(' MAD', ''),
    );
    _city = TextEditingController(text: ref.read(priceCityProvider) ?? '');
  }

  @override
  void dispose() {
    _limit.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final profile = ref.read(profileProvider);
      final limit = _mode == BudgetMode.fixed
          ? Money.parse(_limit.text)
          : profile.budget;
      if (limit.centimes <= 0) {
        throw const FormatException('Enter a positive MAD limit.');
      }
      final saved = await ref
          .read(profileProvider.notifier)
          .saveWithCity(profile.withBudget(_mode, limit), _city.text);
      if (!mounted) return;
      if (saved) {
        Navigator.pop(context);
        return;
      }
      _error = 'Use Retry in the save banner.';
    } on FormatException catch (error) {
      _error = error.message;
    } on StorageFailure catch (error) {
      _error = error.toString();
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Budget settings'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<BudgetMode>(
          initialValue: _mode,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Budget mode'),
          items: [
            for (final mode in BudgetMode.values)
              DropdownMenuItem(value: mode, child: Text(mode.label)),
          ],
          onChanged: (mode) => setState(() => _mode = mode!),
        ),
        if (_mode == BudgetMode.fixed)
          TextField(
            controller: _limit,
            decoration: const InputDecoration(labelText: 'Fixed limit (MAD)'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        TextField(
          controller: _city,
          decoration: const InputDecoration(
            labelText: 'Shopping city (optional)',
          ),
        ),
        if (_error != null) Text(_error!),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Save budget settings'),
      ),
    ],
  );
}

class _PriceProductSearch extends SearchDelegate<Product?> {
  _PriceProductSearch(this.products)
    : super(searchFieldLabel: 'Search grocery catalog');
  final Iterable<Product> products;

  @override
  List<Widget> buildActions(BuildContext context) => [
    IconButton(
      onPressed: () => query = '',
      tooltip: 'Clear search',
      icon: const Icon(Icons.clear),
    ),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, null),
    tooltip: 'Back',
    icon: const Icon(Icons.arrow_back),
  );

  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);

  @override
  Widget buildSuggestions(BuildContext context) {
    final matches = products.where((p) => p.matches(query)).toList();
    if (matches.isEmpty) {
      return const Center(child: Text('No matching products.'));
    }
    return ListView.builder(
      itemCount: matches.length,
      itemBuilder: (context, index) {
        final product = matches[index];
        return ListTile(
          title: Text(product.name),
          onTap: () => close(context, product),
        );
      },
    );
  }
}
