import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/category.dart';
import '../profile/profile_providers.dart';
import 'selected_categories.dart';
import 'grocery_shortcuts.dart';

const _icons = <String, IconData>{
  'other': Icons.more_horiz,
  'proteins': Icons.set_meal_outlined,
  'vegetables': Icons.eco_outlined,
  'fruit': Icons.apple,
  'staples': Icons.bakery_dining_outlined,
  'dairy': Icons.egg_outlined,
  'snacks': Icons.cookie_outlined,
  'beverages': Icons.local_cafe_outlined,
  'cooking': Icons.soup_kitchen_outlined,
  'household': Icons.cleaning_services_outlined,
};

class CategoryGridScreen extends ConsumerWidget {
  const CategoryGridScreen({super.key, this.planning = false});

  final bool planning;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedCategoriesProvider);
    final profile = ref.watch(profileProvider);
    final setupDone = profile.completedSetup || profile.grocerySetup != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Build my weekly groceries'),
        actions: [
          const GroceryShortcuts(),
          IconButton(
            tooltip: 'Your account',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => context.push('/shop/account'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!setupDone && !planning)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Card(
                child: ListTile(
                  leading: const Icon(Icons.home_outlined),
                  title: const Text('Tell Taghra about your household'),
                  subtitle: const Text('Optional. Skip it and shop as usual.'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/shop/profile'),
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Choose categories for this shop.'),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 52 + MediaQuery.textScalerOf(context).scale(65),
              ),
              itemCount: kCategories.length,
              itemBuilder: (context, i) {
                final c = kCategories[i];
                return _CategoryCard(
                  category: c,
                  selected: selected.contains(c.id),
                  onTap: () => ref
                      .read(selectedCategoriesProvider.notifier)
                      .toggle(c.id),
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: selected.isEmpty
                      ? null
                      : () => context.push(
                          planning ? '/shop/products?plan=1' : '/shop/products',
                        ),
                  child: const Text('Continue'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: category.name,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(_icons[category.id], size: 30),
                    if (selected) const Icon(Icons.check_circle),
                  ],
                ),
                const Spacer(),
                Text(
                  category.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
