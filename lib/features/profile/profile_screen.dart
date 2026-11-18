import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/local_store.dart';
import '../../data/product_catalog.dart';
import '../../data/quantity_rules.dart';
import '../../domain/profile.dart';
import '../../domain/restrictions.dart';
import 'profile_providers.dart';
import 'restriction_editor.dart';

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
  late List<HouseholdMember> _members;
  late List<FoodRestriction> _rules;
  late bool _rosterComplete;
  late ShoppingFrequency? _frequency;
  late ShoppingSource? _source;
  late Map<String, ConsumptionFrequency> _consumption;
  bool _saving = false;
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
    _members = [...p.members];
    _rules = p.foodRestrictions;
    _rosterComplete = p.rosterComplete;
    _frequency = p.shoppingFrequency;
    _source = p.shoppingSource;
    _consumption = {...p.consumption};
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

    setState(() {
      _error = null;
      _saving = true;
    });
    var saved = false;
    try {
      saved = await ref
          .read(profileProvider.notifier)
          .saveWithCity(
            HouseholdProfile(
              householdSize: _size,
              budget: budget,
              mealsAtHome: _meals,
              cadence: _cadence,
              shoppingFrequency: _frequency,
              shoppingSource: _source,
              members: List.unmodifiable(_members),
              rosterComplete: _rosterComplete && _members.isNotEmpty,
              consumption: Map.unmodifiable(_consumption),
              restrictions: _restrictions,
              restrictionsNote: _note.text.trim(),
              foodRestrictions: List.unmodifiable(_rules),
              completedSetup: true,
            ),
            _city.text,
          );
    } on StorageFailure {
      saved = false;
    }
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _error = 'Not saved yet. Use Retry in the save banner.';
      });
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Household profile saved.')));
    if (ModalRoute.of(context)?.isCurrent == true) {
      await Navigator.of(context).maybePop();
    }
  }

  Future<void> _editMember([int? index]) async {
    final edited = await showDialog<HouseholdMember>(
      context: context,
      builder: (_) =>
          MemberEditor(member: index == null ? null : _members[index]),
    );
    if (!mounted || edited == null) return;
    setState(() {
      if (index == null) {
        _members.add(edited);
      } else {
        _members[index] = edited;
      }
    });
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
    final catalog = ref.watch(productCatalogProvider);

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
                  'Household members',
                  help: 'List adults and children as needed. An explicit household size takes precedence over the list.',
                ),
                for (var index = 0; index < _members.length; index++)
                  _memberRow(index),
                OutlinedButton.icon(
                  onPressed: _members.length < kMaxHouseholdSize
                      ? () => _editMember()
                      : null,
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Add household member'),
                ),
                if (_members.isNotEmpty)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Everyone is listed'),
                    subtitle: const Text(
                      'Use the list for estimates if the household size is unknown.',
                    ),
                    value: _rosterComplete,
                    onChanged: (value) =>
                        setState(() => _rosterComplete = value!),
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
                _optionalChoice(
                  label: 'Preferred shopping source',
                  value: _source,
                  values: ShoppingSource.values,
                  labelFor: (source) => source.label,
                  onChanged: (source) => setState(() => _source = source),
                ),

                _title('How many of your meals are at home?'),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Unknown'),
                      selected: _meals == null,
                      onSelected: (_) => setState(() => _meals = null),
                    ),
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
                    ChoiceChip(
                      label: const Text('Unknown'),
                      selected: _cadence == null,
                      onSelected: (_) => setState(() => _cadence = null),
                    ),
                    for (final c in ShoppingCadence.values)
                      ChoiceChip(
                        label: Text(c.label),
                        selected: _cadence == c,
                        onSelected: (on) =>
                            setState(() => _cadence = on ? c : null),
                      ),
                  ],
                ),

                _title('How often do you usually shop?'),
                _optionalChoice(
                  label: 'Shopping frequency',
                  value: _frequency,
                  values: ShoppingFrequency.values,
                  labelFor: (frequency) => frequency.label,
                  onChanged: (frequency) =>
                      setState(() => _frequency = frequency),
                ),
                _title(
                  'Allergies or dietary restrictions',
                  help: 'Saved restrictions can flag possible matches. Allergen information is unverified. Check the exact label or ask the seller.',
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
                      'Household restrictions are unknown.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (_restrictions == RestrictionsStatus.hasRestrictions)
                  RestrictionEditor(
                    rules: _rules,
                    onChanged: (rules) => setState(() => _rules = rules),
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
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Product consumption'),
                  subtitle: const Text(
                    'Optional frequency answers for estimates and essentials.',
                  ),
                  children: [
                    for (final id in kConsumptionQuestions)
                      _optionalChoice(
                        label: catalog.byId(id).name,
                        value: _consumption[id],
                        values: ConsumptionFrequency.values,
                        labelFor: (frequency) => frequency.label,
                        onChanged: (frequency) => setState(() {
                          if (frequency == null) {
                            _consumption.remove(id);
                          } else {
                            _consumption[id] = frequency;
                          }
                        }),
                      ),
                  ],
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
                  onPressed: _saving ? null : _save,
                  child: const Text('Save'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _memberRow(int index) {
    final member = _members[index];
    return ListTile(
      key: ValueKey(member.id),
      contentPadding: EdgeInsets.zero,
      title: Text(member.name.isEmpty ? 'Member ${index + 1}' : member.name),
      subtitle: Text(
        '${member.role.label} · ${restrictionStatusLabel(member.restrictions)}',
      ),
      onTap: () => _editMember(index),
      trailing: IconButton(
        tooltip: 'Remove household member',
        icon: const Icon(Icons.remove_circle_outline),
        onPressed: () => setState(() {
          _members.removeAt(index);
          _rosterComplete = false;
        }),
      ),
    );
  }

  Widget _optionalChoice<T extends Enum>({
    required String label,
    required T? value,
    required List<T> values,
    required String Function(T) labelFor,
    required ValueChanged<T?> onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: DropdownButtonFormField<T>(
      isExpanded: true,
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      hint: const Text('Unknown'),
      items: [
        const DropdownMenuItem(value: null, child: Text('Unknown')),
        for (final option in values)
          DropdownMenuItem(value: option, child: Text(labelFor(option))),
      ],
      onChanged: onChanged,
    ),
  );
}
