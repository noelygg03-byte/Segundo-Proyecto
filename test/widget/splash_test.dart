import 'package:festival_de_barrio/app/splash_page.dart';
import 'package:festival_de_barrio/shared/widgets/festival_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('La splash muestra el logo y da paso a la app', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SplashGate(child: Text('Pantalla inicial'))),
    );

    expect(find.byType(FestivalLogo), findsOneWidget);
    expect(find.text('Pantalla inicial'), findsNothing);

    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Pantalla inicial'), findsOneWidget);
  });

  testWidgets('Tocar la splash la salta', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SplashGate(child: Text('Pantalla inicial'))),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byType(SplashPage));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Pantalla inicial'), findsOneWidget);
  });
}
