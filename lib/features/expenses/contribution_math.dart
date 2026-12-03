class ContributionMath {
  const ContributionMath._();

  static int outstandingCents({
    required int balanceCents,
    required Iterable<int> paidCents,
  }) {
    if (balanceCents >= 0) return 0;
    final paid = paidCents.fold<int>(0, (total, cents) => total + cents);
    final outstanding = -balanceCents - paid;
    return outstanding > 0 ? outstanding : 0;
  }
}
