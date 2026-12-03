class ExpenseMath {
  const ExpenseMath._();

  /// Splits cents in selection order. Earlier participants receive the
  /// remainder cents, so the result always sums exactly to [totalCents].
  static List<int> equalSplit(int totalCents, int participantCount) {
    if (totalCents <= 0 || participantCount <= 0) {
      throw ArgumentError(
        'El importe y los participantes deben ser positivos.',
      );
    }
    if (totalCents < participantCount) {
      throw ArgumentError(
        'Cada participante debe recibir al menos un céntimo.',
      );
    }
    final base = totalCents ~/ participantCount;
    final remainder = totalCents % participantCount;
    return List<int>.generate(
      participantCount,
      (index) => base + (index < remainder ? 1 : 0),
    );
  }

  static int sumSplits(Iterable<int> splits) =>
      splits.fold<int>(0, (sum, cents) => sum + cents);

  static int balance({required int paidCents, required int assignedCents}) =>
      paidCents - assignedCents;

  static bool isExactSplit(int totalCents, Iterable<int> splits) =>
      splits.isNotEmpty &&
      splits.every((cents) => cents > 0) &&
      sumSplits(splits) == totalCents;

  static bool isDateWithinEdition({
    required DateTime date,
    required DateTime startDate,
    required DateTime endDate,
  }) {
    final expenseDay = DateTime(date.year, date.month, date.day);
    final firstDay = DateTime(startDate.year, startDate.month, startDate.day);
    final lastDay = DateTime(endDate.year, endDate.month, endDate.day);
    return !expenseDay.isBefore(firstDay) && !expenseDay.isAfter(lastDay);
  }
}
