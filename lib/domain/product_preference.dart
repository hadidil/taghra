enum ProductPreference {
  buyRegularly('Buy regularly'),
  buyOccasionally('Buy occasionally'),
  avoid('Avoid'),
  alreadyHave('Already have'),
  noPreference('No preference');

  const ProductPreference(this.label);
  final String label;
}
