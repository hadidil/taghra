class Category {
  const Category({required this.id, required this.name});

  final String id;
  final String name;
}

const kCategories = [
  Category(id: 'other', name: 'Other items'),
  Category(id: 'proteins', name: 'Proteins'),
  Category(id: 'vegetables', name: 'Vegetables'),
  Category(id: 'fruit', name: 'Fruit'),
  Category(id: 'staples', name: 'Carbs & staples'),
  Category(id: 'dairy', name: 'Dairy'),
  Category(id: 'snacks', name: 'Snacks'),
  Category(id: 'beverages', name: 'Beverages'),
  Category(id: 'cooking', name: 'Cooking essentials'),
  Category(id: 'household', name: 'Household goods'),
];
