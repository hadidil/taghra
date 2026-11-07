import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../domain/category.dart';
import '../profile/profile_providers.dart';
import 'selected_categories.dart';

const _icons = <String, IconData>{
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
  const CategoryGridScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedCategoriesProvider);
    final setupDone = ref.watch(profileProvider).completedSetup;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Build my weekly groceries'),
        actions: [
          IconButton(
            tooltip: 'Your household',
            icon: const Icon(Icons.person_outline),
            onPressed: () => context.push('/shop/profile'),
          ),
          IconButton(
            tooltip: 'Open cart',
            icon: const Icon(Icons.shopping_cart_outlined),
            onPressed: () => context.push('/shop/cart'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!setupDone)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.home_outlined,
                    color: TaghraColors.sage,
                  ),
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
              child: Text('Which categories do you usually buy?'),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.25,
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
                      : () => context.push('/shop/products'),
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
            color: selected ? TaghraColors.sage : TaghraColors.border,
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
                    Icon(
                      _icons[category.id],
                      size: 30,
                      color: TaghraColors.sage,
                    ),
                    if (selected)
                      const Icon(Icons.check_circle, color: TaghraColors.sage),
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
