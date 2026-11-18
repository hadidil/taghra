enum BudgetMode {
  fixed('Fixed MAD budget'),
  minimize('Minimize spending'),
  estimate('Estimate required budget');

  const BudgetMode(this.label);
  final String label;
}
