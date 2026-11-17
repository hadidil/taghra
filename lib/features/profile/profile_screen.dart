import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../domain/profile.dart';
import '../budget/budget_providers.dart';
import 'profile_providers.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late int? _size;
  late MealsAtHome? _meals;
  late ShoppingCadence? _cadence;
  late RestrictionsStatus _restrictions;
  late final TextEditingController _budget;
  late final TextEditingController _city;
  late final TextEditingController _note;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider);
    _size = p.householdSize;
    _meals = p.mealsAtHome;
    _cadence = p.cadence;
    _restrictions = p.restrictions;
    _budget = TextEditingController(
      text: p.budget.toString().replaceAll(' MAD', ''),
    );
    _city = TextEditingController(text: ref.read(priceCityProvider) ?? '');
    _note = TextEditingController(text: p.restrictionsNote);
  }

  @override
  void dispose() {
    _budget.dispose();
    _city.dispose();
    _note.dispose();
    super.dispose();
  }

  Money? _parseMoney(String text) {
    try {
      return Money.parse(text);
    } on FormatException {
      return null;
    }
  }

  Future<void> _save() async {
    final budget = _parseMoney(_budget.text);
    if (budget == null || budget.centimes <= 0) {
      setState(() => _error = 'Enter your budget in MAD, like 350');
      return;
    }
    if (budget.centimes > 10000000) {
      setState(() => _error = 'That budget looks too large. Check the amount.');
      return;
    }

    final citySave = ref.read(priceCityProvider.notifier).set(_city.text);
    final profileSave = ref
        .read(profileProvider.notifier)
        .save(
          HouseholdProfile(
            householdSize: _size,
            budget: budget,
            mealsAtHome: _meals,
            cadence: _cadence,
            restrictions: _restrictions,
            restrictionsNote:
                _restrictions == RestrictionsStatus.hasRestrictions
                ? _note.text.trim()
                : '',
            completedSetup: true,
          ),
        );

    final saved = await Future.wait([citySave, profileSave]);
    if (!mounted) return;
    if (saved.any((value) => !value)) {
      setState(() => _error = 'Not saved yet. Use Retry in the save banner.');
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Household profile saved.')));
    context.pop();
  }

  Widget _title(String text, {String? help}) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: textTheme.titleMedium),
          if (help != null) Text(help, style: textTheme.bodySmall),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cityEmpty = _city.text.trim().isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Your household')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Everything here is optional and you can change it any '
                    'time. Leave a question empty if you are not sure. This '
                    'information stays on your device.',
                  ),
                ),

                _title('How many people are in your household?'),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Fewer people',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: (_size == null || _size! <= 1)
                          ? null
                          : () => setState(() => _size = _size! - 1),
                    ),
                    SizedBox(
                      width: 80,
                      child: Text(
                        _size == null ? 'Not sure' : '$_size',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'More people',
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: (_size != null && _size! >= kMaxHouseholdSize)
                          ? null
                          : () => setState(() => _size = (_size ?? 0) + 1),
                    ),
                    const Spacer(),
                    if (_size != null)
                      TextButton(
                        onPressed: () => setState(() => _size = null),
                        child: const Text('Not sure'),
                      ),
                  ],
                ),

                _title(
                  'Budget for a shop (MAD)',
                  help:
                      'A planning limit. Taghra only says you are within it '
                      'when every price is confirmed.',
                ),
                TextField(
                  controller: _budget,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Budget (MAD)',
                    border: OutlineInputBorder(),
                  ),
                ),

                _title(
                  'Where do you shop? (city)',
                  help: 'Used to pick local prices.',
                ),
                TextField(
                  controller: _city,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'City',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (cityEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Without a city, prices cannot be confirmed and your '
                      'budget check stays pending.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),

                _title('How many of your meals are at home?'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in MealsAtHome.values)
                      ChoiceChip(
                        label: Text(m.label),
                        selected: _meals == m,
                        onSelected: (on) =>
                            setState(() => _meals = on ? m : null),
                      ),
                  ],
                ),

                _title('What kind of shop is this usually?'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final c in ShoppingCadence.values)
                      ChoiceChip(
                        label: Text(c.label),
                        selected: _cadence == c,
                        onSelected: (on) =>
                            setState(() => _cadence = on ? c : null),
                      ),
                  ],
                ),

                _title(
                  'Allergies or dietary restrictions',
                  help:
                      'Taghra does not filter products by allergy yet and '
                      'cannot guarantee safety from incomplete data. Always '
                      'check labels.',
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('None'),
                      selected: _restrictions == RestrictionsStatus.none,
                      onSelected: (on) => setState(
                        () => _restrictions = on
                            ? RestrictionsStatus.none
                            : RestrictionsStatus.unanswered,
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('Yes, some'),
                      selected:
                          _restrictions == RestrictionsStatus.hasRestrictions,
                      onSelected: (on) => setState(
                        () => _restrictions = on
                            ? RestrictionsStatus.hasRestrictions
                            : RestrictionsStatus.unanswered,
                      ),
                    ),
                  ],
                ),
                if (_restrictions == RestrictionsStatus.unanswered)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Not answered. This is treated as unknown, not as "none".',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (_restrictions == RestrictionsStatus.hasRestrictions)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextField(
                      controller: _note,
                      maxLength: 200,
                      decoration: const InputDecoration(
                        labelText: 'Which ones? (for your own reference)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('Save'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
