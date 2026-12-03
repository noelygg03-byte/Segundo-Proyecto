import 'package:festival_de_barrio/features/expenses/contribution_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ContributionMath.outstandingCents', () {
    test('subtracts completed contributions from a negative balance', () {
      expect(
        ContributionMath.outstandingCents(
          balanceCents: -5000,
          paidCents: [2000],
        ),
        3000,
      );
    });

    test('does not request money after the balance is covered', () {
      expect(
        ContributionMath.outstandingCents(
          balanceCents: -5000,
          paidCents: [5000, 100],
        ),
        0,
      );
    });

    test('does not request contributions from a positive balance', () {
      expect(
        ContributionMath.outstandingCents(balanceCents: 5000, paidCents: []),
        0,
      );
    });
  });
}
