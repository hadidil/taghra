import '../domain/product.dart';

const kSeedProducts = [
  // Proteins
  Product(
    id: 'chicken',
    categoryId: 'proteins',
    name: 'Chicken',
    aliases: ['poulet', 'djaj', 'دجاج'],
  ),
  Product(
    id: 'eggs',
    categoryId: 'proteins',
    name: 'Eggs',
    aliases: ['oeufs', 'œufs', 'bid', 'بيض'],
  ),
  Product(
    id: 'beef',
    categoryId: 'proteins',
    name: 'Beef',
    aliases: ['boeuf', 'bœuf', 'لحم بقري'],
  ),
  Product(
    id: 'sardines',
    categoryId: 'proteins',
    name: 'Sardines',
    aliases: ['sardine', 'سردين'],
  ),
  Product(
    id: 'tuna',
    categoryId: 'proteins',
    name: 'Tuna (tin)',
    aliases: ['thon', 'تونة'],
  ),

  // Vegetables
  Product(
    id: 'potatoes',
    categoryId: 'vegetables',
    name: 'Potatoes',
    aliases: ['pommes de terre', 'batata', 'بطاطس'],
  ),
  Product(
    id: 'tomatoes',
    categoryId: 'vegetables',
    name: 'Tomatoes',
    aliases: ['tomates', 'matisha', 'طماطم'],
  ),
  Product(
    id: 'onions',
    categoryId: 'vegetables',
    name: 'Onions',
    aliases: ['oignons', 'bsla', 'بصل', 'بصلة'],
  ),
  Product(
    id: 'carrots',
    categoryId: 'vegetables',
    name: 'Carrots',
    aliases: ['carottes', 'جزر'],
  ),
  Product(
    id: 'zucchini',
    categoryId: 'vegetables',
    name: 'Zucchini',
    aliases: ['courgettes', 'كوسة'],
  ),

  // Fruit
  Product(
    id: 'bananas',
    categoryId: 'fruit',
    name: 'Bananas',
    aliases: ['bananes', 'banane', 'موز'],
  ),
  Product(
    id: 'apples',
    categoryId: 'fruit',
    name: 'Apples',
    aliases: ['pommes', 'تفاح'],
  ),
  Product(
    id: 'oranges',
    categoryId: 'fruit',
    name: 'Oranges',
    aliases: ['برتقال'],
  ),
  Product(
    id: 'lemons',
    categoryId: 'fruit',
    name: 'Lemons',
    aliases: ['citrons', 'ليمون', 'حامض'],
  ),

  // Carbs & staples
  Product(
    id: 'bread',
    categoryId: 'staples',
    name: 'Bread',
    aliases: ['pain', 'khobz', 'خبز'],
  ),
  Product(
    id: 'pasta',
    categoryId: 'staples',
    name: 'Pasta',
    aliases: ['pâtes', 'pates', 'makarona', 'معكرونة'],
  ),
  Product(
    id: 'rice',
    categoryId: 'staples',
    name: 'Rice',
    aliases: ['riz', 'أرز', 'رز'],
  ),
  Product(
    id: 'flour',
    categoryId: 'staples',
    name: 'Flour',
    aliases: ['farine', 'دقيق'],
  ),
  Product(
    id: 'couscous',
    categoryId: 'staples',
    name: 'Couscous',
    aliases: ['كسكس'],
  ),

  // Dairy
  Product(
    id: 'milk',
    categoryId: 'dairy',
    name: 'Milk',
    aliases: ['lait', 'حليب'],
  ),
  Product(
    id: 'yogurt',
    categoryId: 'dairy',
    name: 'Yogurt',
    aliases: ['yaourt', 'زبادي'],
  ),
  Product(
    id: 'butter',
    categoryId: 'dairy',
    name: 'Butter',
    aliases: ['beurre', 'زبدة'],
  ),
  Product(
    id: 'cheese',
    categoryId: 'dairy',
    name: 'Cheese',
    aliases: ['fromage', 'جبن'],
  ),

  // Snacks
  Product(
    id: 'biscuits',
    categoryId: 'snacks',
    name: 'Biscuits',
    aliases: ['biscuit', 'بسكويت'],
  ),
  Product(
    id: 'chocolate',
    categoryId: 'snacks',
    name: 'Chocolate',
    aliases: ['chocolat', 'شوكولا'],
  ),
  Product(id: 'chips', categoryId: 'snacks', name: 'Chips', aliases: ['شيبس']),

  // Beverages
  Product(
    id: 'water',
    categoryId: 'beverages',
    name: 'Water',
    aliases: ['eau', 'ماء'],
  ),
  Product(
    id: 'tea',
    categoryId: 'beverages',
    name: 'Tea',
    aliases: ['thé', 'the', 'atay', 'شاي'],
  ),
  Product(
    id: 'coffee',
    categoryId: 'beverages',
    name: 'Coffee',
    aliases: ['café', 'cafe', 'قهوة'],
  ),
  Product(
    id: 'juice',
    categoryId: 'beverages',
    name: 'Juice',
    aliases: ['jus', 'عصير'],
  ),

  // Cooking essentials
  Product(
    id: 'garlic',
    categoryId: 'cooking',
    name: 'Garlic',
    aliases: ['ail', 'touma', 'ثوم'],
  ),
  Product(
    id: 'tomato_paste',
    categoryId: 'cooking',
    name: 'Tomato paste',
    aliases: ['concentré de tomate', 'concentre de tomate', 'معجون الطماطم'],
  ),
  Product(
    id: 'cooking_oil',
    categoryId: 'cooking',
    name: 'Cooking oil',
    aliases: ['huile', 'زيت'],
  ),
  Product(
    id: 'salt',
    categoryId: 'cooking',
    name: 'Salt',
    aliases: ['sel', 'ملح'],
  ),
  Product(
    id: 'sugar',
    categoryId: 'cooking',
    name: 'Sugar',
    aliases: ['sucre', 'سكر'],
  ),

  // Household goods
  Product(
    id: 'dish_soap',
    categoryId: 'household',
    name: 'Dish soap',
    aliases: ['liquide vaisselle', 'صابون الأواني'],
  ),
  Product(
    id: 'laundry',
    categoryId: 'household',
    name: 'Laundry detergent',
    aliases: ['lessive', 'مسحوق الغسيل'],
  ),
  Product(
    id: 'toilet_paper',
    categoryId: 'household',
    name: 'Toilet paper',
    aliases: ['papier toilette', 'ورق المرحاض'],
  ),
  Product(
    id: 'bleach',
    categoryId: 'household',
    name: 'Bleach',
    aliases: ['eau de javel', 'جافيل'],
  ),
];
Product productById(String id) => kSeedProducts.firstWhere((p) => p.id == id);
