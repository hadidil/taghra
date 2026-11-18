import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../data/local_store.dart';
import '../../domain/profile.dart';
import '../../domain/restrictions.dart';
import 'profile_providers.dart';
import 'restriction_editor.dart';

class QuickSetupScreen extends ConsumerStatefulWidget {
  const QuickSetupScreen({super.key});

  @override
  ConsumerState<QuickSetupScreen> createState() => _QuickSetupScreenState();
}

class _QuickSetupScreenState extends ConsumerState<QuickSetupScreen> {
  late int? _size;
  late ShoppingCadence? _cadence;
  late RestrictionsStatus _restrictions;
  late List<FoodRestriction> _rules;
  final _budget = TextEditingController();
  late final TextEditingController _city;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(profileProvider);
    _size = profile.householdSize;
    _cadence = profile.cadence;
    _restrictions = profile.restrictions;
    _rules = profile.foodRestrictions;
    _city = TextEditingController(text: ref.read(priceCityProvider) ?? '');
  }

  @override
  void dispose() {
    _budget.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final text = _budget.text.trim();
      final budget = text.isEmpty ? null : Money.parse(text);
      if (budget != null && budget.centimes <= 0) {
        throw const FormatException(
          'Enter a positive budget or leave it blank.',
        );
      }
      final saved = await ref
          .read(profileProvider.notifier)
          .saveQuickSetup(
            size: _size,
            cadence: _cadence,
            restrictions: _restrictions,
            rules: _rules,
            budget: budget,
            city: _city.text,
          );
      if (!mounted) return;
      if (saved) {
        context.pushReplacement('/shop?plan=1');
        return;
      }
      _error = 'Use Retry in the save banner to save these answers.';
    } on StorageFailure catch (error) {
      _error = error.toString();
    } on FormatException catch (error) {
      _error = error.message;
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Quick grocery setup')),
    body: Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            children: [
              const Text(
                'Answer what you know. You can review your suggestions and finish household settings later.',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _size,
                isExpanded: true,
                hint: const Text('Unknown'),
                decoration: const InputDecoration(labelText: 'Household size'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Unknown')),
                  for (var people = 1; people <= kMaxHouseholdSize; people++)
                    DropdownMenuItem(
                      value: people,
                      child: Text(people == 1 ? '1 person' : '$people people'),
                    ),
                ],
                onChanged: (value) => setState(() => _size = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ShoppingCadence>(
                initialValue: _cadence,
                isExpanded: true,
                hint: const Text('Unknown'),
                decoration: const InputDecoration(
                  labelText: 'Shopping cadence',
                ),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Unknown')),
                  for (final cadence in ShoppingCadence.values)
                    DropdownMenuItem(
                      value: cadence,
                      child: Text(cadence.label),
                    ),
                ],
                onChanged: (value) => setState(() => _cadence = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<RestrictionsStatus>(
                initialValue: _restrictions,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Dietary safety restrictions',
                ),
                items: [
                  for (final status in RestrictionsStatus.values)
                    DropdownMenuItem(
                      value: status,
                      child: Text(restrictionStatusLabel(status)),
                    ),
                ],
                onChanged: (value) => setState(() => _restrictions = value!),
              ),
              if (_restrictions == RestrictionsStatus.hasRestrictions)
                RestrictionEditor(
                  rules: _rules,
                  onChanged: (rules) => setState(() => _rules = rules),
                ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Allergen information is unverified. Check product labels or ask the seller.',
                ),
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Budget and city (optional)'),
                children: [
                  TextField(
                    controller: _budget,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Fixed shopping limit (MAD)',
                    ),
                  ),
                  TextField(
                    controller: _city,
                    decoration: const InputDecoration(
                      labelText: 'Shopping city',
                    ),
                  ),
                ],
              ),
              if (_error case final error?)
                Semantics(liveRegion: true, child: Text(error)),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _saving ? null : _continue,
              child: Text(
                _saving ? 'Saving answers…' : 'Save and choose categories',
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
