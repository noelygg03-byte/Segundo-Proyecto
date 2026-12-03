import 'package:flutter_test/flutter_test.dart';

import 'package:festival_de_barrio/features/expenses/expense_math.dart';

void main() {
  group('ExpenseMath.equalSplit', () {
    test('reparte 10 euros entre tres personas en orden', () {
      expect(ExpenseMath.equalSplit(1000, 3), [334, 333, 333]);
    });

    test('conserva exactamente todos los céntimos', () {
      final split = ExpenseMath.equalSplit(1999, 6);
      expect(ExpenseMath.sumSplits(split), 1999);
      expect(split.where((cents) => cents == 334).length, 1);
    });

    test('rechaza menos céntimos que participantes', () {
      expect(() => ExpenseMath.equalSplit(2, 3), throwsArgumentError);
    });
  });

  group('Reparto personalizado y validación', () {
    test('acepta un reparto personalizado exacto', () {
      expect(ExpenseMath.isExactSplit(2000, [1000, 500, 500]), isTrue);
    });

    test('rechaza 19,99 EUR para un gasto de 20,00 EUR', () {
      expect(ExpenseMath.isExactSplit(2000, [999, 500, 500]), isFalse);
    });

    test('rechaza importes no positivos', () {
      expect(ExpenseMath.isExactSplit(2000, [2000, 0]), isFalse);
    });
  });

  group('Balance', () {
    test('calcula saldo como pagado menos asignado', () {
      expect(ExpenseMath.balance(paidCents: 15000, assignedCents: 5000), 10000);
      expect(ExpenseMath.balance(paidCents: 0, assignedCents: 5000), -5000);
    });

    test('el alquiler de 150 EUR repartido entre tres suma cero', () {
      final balances = [10000, -5000, -5000];
      expect(balances[0], 10000);
      expect(balances[1], -5000);
      expect(balances[2], -5000);
      expect(ExpenseMath.sumSplits(balances), 0);
    });
  });

  group('Fecha del gasto', () {
    final start = DateTime(2027, 4, 23);
    final end = DateTime(2027, 5, 2);

    test('acepta los límites de la edición', () {
      expect(
        ExpenseMath.isDateWithinEdition(
          date: start,
          startDate: start,
          endDate: end,
        ),
        isTrue,
      );
      expect(
        ExpenseMath.isDateWithinEdition(
          date: end,
          startDate: start,
          endDate: end,
        ),
        isTrue,
      );
    });

    test('rechaza fechas anteriores o posteriores a la edición', () {
      expect(
        ExpenseMath.isDateWithinEdition(
          date: DateTime(2027, 4, 15),
          startDate: start,
          endDate: end,
        ),
        isFalse,
      );
      expect(
        ExpenseMath.isDateWithinEdition(
          date: DateTime(2027, 5, 3),
          startDate: start,
          endDate: end,
        ),
        isFalse,
      );
    });
  });
}
