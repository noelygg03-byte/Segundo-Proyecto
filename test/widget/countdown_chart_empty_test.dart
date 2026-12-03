import 'package:festival_de_barrio/features/editions/edition_countdown.dart';
import 'package:festival_de_barrio/features/expenses/expense_donut_chart.dart';
import 'package:festival_de_barrio/shared/widgets/empty_state.dart';
import 'package:festival_de_barrio/shared/widgets/night_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FairSchedule', () {
    final schedule = FairSchedule.of(const {
      'start_date': '2027-04-23',
      'end_date': '2027-05-02',
    });

    test('distingue antes, durante y después de la feria', () {
      expect(schedule.phaseAt(DateTime(2027, 4, 22, 23)), FairPhase.upcoming);
      expect(schedule.phaseAt(DateTime(2027, 4, 23)), FairPhase.running);
      expect(schedule.phaseAt(DateTime(2027, 5, 2, 23, 59)), FairPhase.running);
      expect(schedule.phaseAt(DateTime(2027, 5, 3)), FairPhase.finished);
    });

    test('cuenta los días de feria', () {
      expect(schedule.totalDays, 10);
      expect(schedule.dayNumber(DateTime(2027, 4, 25, 12)), 3);
    });

    test('genera el texto corto de las tarjetas', () {
      expect(schedule.shortLabel(DateTime(2027, 4, 13, 18)), 'Faltan 10 días');
      expect(schedule.shortLabel(DateTime(2027, 4, 22, 9)), '¡Empieza mañana!');
      expect(
        schedule.shortLabel(DateTime(2027, 4, 24, 9)),
        'En marcha · día 2',
      );
      expect(schedule.shortLabel(DateTime(2027, 5, 10)), isNull);
    });

    test('tolera ediciones sin fechas válidas', () {
      expect(FairSchedule.tryOf(const {'start_date': null}), isNull);
    });
  });

  group('donutSlices', () {
    test('agrupa en "Resto" lo que pasa de cinco categorías', () {
      final rows = [
        for (final (i, c) in ['a', 'b', 'c', 'd', 'e', 'f', 'g'].indexed)
          {'category': c, 'amount_cents': 1000 * (7 - i)},
      ];
      final slices = donutSlices(rows: rows, rankingRows: rows, labels: {});
      expect(slices, hasLength(6));
      expect(slices.last.label, 'Resto');
      expect(slices.last.key, isNull);
      expect(slices.last.cents, 2000 + 1000);
    });

    test('el color de una categoría no cambia al filtrar', () {
      final all = [
        {'category': 'food', 'amount_cents': 9000},
        {'category': 'decoration', 'amount_cents': 1000},
      ];
      final filtered = [all.last];
      final full = donutSlices(rows: all, rankingRows: all, labels: {});
      final only = donutSlices(rows: filtered, rankingRows: all, labels: {});
      expect(only.single.color, full.last.color);
    });
  });

  testWidgets('El donut ordena por importe y filtra al tocar la leyenda', (
    tester,
  ) async {
    var selected = 'all';
    final rows = [
      {'category': 'food', 'amount_cents': 2000},
      {'category': 'decoration', 'amount_cents': 6000},
      {'category': 'food', 'amount_cents': 2000},
    ];
    final slices = donutSlices(
      rows: rows,
      rankingRows: rows,
      labels: const {'food': 'Comida', 'decoration': 'Decoración'},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ExpenseDonutCard(
              slices: slices,
              selected: selected,
              onSelect: (value) => setState(() => selected = value),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gastos por categoría'), findsOneWidget);
    expect(find.text('60 %'), findsOneWidget);
    expect(find.text('40 %'), findsOneWidget);
    // Mayor importe primero.
    expect(
      tester.getTopLeft(find.text('Decoración')).dy,
      lessThan(tester.getTopLeft(find.text('Comida')).dy),
    );

    await tester.tap(find.text('Comida'));
    await tester.pumpAndSettle();
    expect(selected, 'food');
    expect(find.text('Quitar filtro'), findsOneWidget);

    await tester.tap(find.text('Quitar filtro'));
    await tester.pumpAndSettle();
    expect(selected, 'all');
  });

  testWidgets('Las luces del fondo se animan y paran con movimiento reducido', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: NightBackground()));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);

    final dispatcher = TestWidgetsFlutterBinding.instance.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const MaterialApp(home: NightBackground()));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('El estado vacío muestra título y mensaje', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EmptyState(
            icon: Icons.folder_open_rounded,
            title: 'Aún no hay archivos',
            message: 'Aparecerán aquí.',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aún no hay archivos'), findsOneWidget);
    expect(find.text('Aparecerán aquí.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
