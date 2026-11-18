import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/local_id.dart';
import '../../data/product_catalog.dart';
import '../../domain/profile.dart';
import '../../domain/restrictions.dart';

String restrictionStatusLabel(RestrictionsStatus status) => switch (status) {
  RestrictionsStatus.unanswered => 'Unknown',
  RestrictionsStatus.none => 'None reported',
  RestrictionsStatus.hasRestrictions => 'Restrictions reported',
};

class RestrictionEditor extends ConsumerWidget {
  const RestrictionEditor({
    super.key,
    required this.rules,
    required this.onChanged,
  });

  final List<FoodRestriction> rules;
  final ValueChanged<List<FoodRestriction>> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(productCatalogProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final rule in rules)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              rule.allergen?.label ?? catalog.byId(rule.productId!).name,
            ),
            subtitle: Text(rule.kind.label),
            trailing: IconButton(
              tooltip: 'Remove restriction',
              icon: const Icon(Icons.close),
              onPressed: () => onChanged([...rules]..remove(rule)),
            ),
          ),
        OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Add a restriction'),
          onPressed: () async {
            final rule = await showDialog<FoodRestriction>(
              context: context,
              builder: (_) => const _RestrictionDialog(),
            );
            if (context.mounted && rule != null && !rules.contains(rule)) {
              onChanged([...rules, rule]);
            }
          },
        ),
      ],
    );
  }
}

class _RestrictionDialog extends ConsumerStatefulWidget {
  const _RestrictionDialog();

  @override
  ConsumerState<_RestrictionDialog> createState() => _RestrictionDialogState();
}

class _RestrictionDialogState extends ConsumerState<_RestrictionDialog> {
  RestrictionKind _kind = RestrictionKind.allergy;
  bool _specificProduct = false;
  Allergen? _allergen;
  String? _productId;

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productCatalogProvider).products;
    final selection = _specificProduct
        ? (_productId == null
              ? null
              : FoodRestriction.product(_kind, _productId!))
        : (_allergen == null
              ? null
              : FoodRestriction.allergen(_kind, _allergen!));
    return AlertDialog(
      title: const Text('Add a restriction'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<RestrictionKind>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'Restriction type'),
            items: [
              for (final kind in RestrictionKind.values)
                DropdownMenuItem(value: kind, child: Text(kind.label)),
            ],
            onChanged: (kind) => setState(() => _kind = kind!),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Specific catalog product'),
            value: _specificProduct,
            onChanged: (value) => setState(() => _specificProduct = value),
          ),
          if (_specificProduct)
            DropdownButtonFormField<String>(
              initialValue: _productId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Product to flag'),
              items: [
                for (final product in products)
                  DropdownMenuItem(
                    value: product.id,
                    child: Text(product.name),
                  ),
              ],
              onChanged: (id) => setState(() => _productId = id),
            )
          else
            DropdownButtonFormField<Allergen>(
              initialValue: _allergen,
              decoration: const InputDecoration(labelText: 'Allergen to flag'),
              items: [
                for (final allergen in Allergen.values)
                  DropdownMenuItem(
                    value: allergen,
                    child: Text(allergen.label),
                  ),
              ],
              onChanged: (allergen) => setState(() => _allergen = allergen),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: selection == null
              ? null
              : () => Navigator.pop(context, selection),
          child: const Text('Add restriction'),
        ),
      ],
    );
  }
}

class MemberEditor extends StatefulWidget {
  const MemberEditor({super.key, this.member});

  final HouseholdMember? member;

  @override
  State<MemberEditor> createState() => _MemberEditorState();
}

class _MemberEditorState extends State<MemberEditor> {
  late String _name;
  late MemberRole _role;
  late RestrictionsStatus _status;
  late List<FoodRestriction> _rules;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    _name = member?.name ?? '';
    _role = member?.role ?? MemberRole.unknown;
    _status = member?.restrictions ?? RestrictionsStatus.unanswered;
    _rules = member?.foodRestrictions ?? const [];
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.member == null ? 'Add household member' : 'Edit household member',
    ),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          initialValue: _name,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Name or nickname (optional)',
          ),
          onChanged: (value) => _name = value,
        ),
        DropdownButtonFormField<MemberRole>(
          initialValue: _role,
          decoration: const InputDecoration(labelText: 'Household role'),
          items: [
            for (final role in MemberRole.values)
              DropdownMenuItem(value: role, child: Text(role.label)),
          ],
          onChanged: (role) => setState(() => _role = role!),
        ),
        DropdownButtonFormField<RestrictionsStatus>(
          initialValue: _status,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Member restrictions'),
          items: [
            for (final status in RestrictionsStatus.values)
              DropdownMenuItem(
                value: status,
                child: Text(restrictionStatusLabel(status)),
              ),
          ],
          onChanged: (status) => setState(() => _status = status!),
        ),
        if (_status == RestrictionsStatus.hasRestrictions)
          RestrictionEditor(
            rules: _rules,
            onChanged: (rules) => setState(() => _rules = rules),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          HouseholdMember(
            id: widget.member?.id ?? newLocalId(),
            name: _name.trim(),
            role: _role,
            restrictions: _status,
            foodRestrictions: _rules,
          ),
        ),
        child: const Text('Save member'),
      ),
    ],
  );
}
