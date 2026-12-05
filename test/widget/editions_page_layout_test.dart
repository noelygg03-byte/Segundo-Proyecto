import 'package:festival_de_barrio/features/editions/editions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Las luces del fondo se animan sin fin; con "reducir movimiento" se
  // quedan quietas y pumpAndSettle puede terminar.
  setUp(() {
    TestWidgetsFlutterBinding
        .instance
        .platformDispatcher
        .accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
  });
  tearDown(() {
    TestWidgetsFlutterBinding.instance.platformDispatcher
        .clearAccessibilityFeaturesTestValue();
  });

  setUpAll(() async {
    const channel = MethodChannel('plugins.flutter.io/shared_preferences');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getAll') return <String, Object>{};
          return null;
        });
    await initializeDateFormatting('es_ES');
    try {
      Supabase.instance.client;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://example.supabase.co',
        publishableKey: 'test-anon-key',
      );
    }
  });

  for (final size in <Size>[
    const Size(320, 480),
    const Size(390, 844),
    const Size(800, 600),
    const Size(1440, 900),
    const Size(1450, 768),
    const Size(1024, 420),
  ]) {
    testWidgets('EditionsPage se adapta a $size sin overflow', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: EditionsPage()));
      await tester.pumpAndSettle();

      expect(find.text('Festival de Barrio'), findsOneWidget);
      expect(find.text('Activas'), findsOneWidget);
      expect(find.text('Archivadas'), findsOneWidget);
      expect(find.text('Nueva edición'), findsOneWidget);
      expect(find.byTooltip('Aceptar invitación'), findsOneWidget);
      expect(find.byTooltip('Mi perfil'), findsOneWidget);
      expect(find.byTooltip('Cerrar sesión'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == const Color(0xFFFFFCF4),
        ),
        findsOneWidget,
      );
      final createButton = find.ancestor(
        of: find.text('Nueva edición'),
        matching: find.byType(FilledButton),
      );
      final createButtonSize = tester.getSize(createButton);
      // Píldora del ancho de su texto, como «Añadir actividad»: 42 de alto
      // en el móvil y 48 en pantallas grandes.
      expect(createButtonSize.height, size.width <= 480 ? 42 : 48);
      expect(createButtonSize.width, lessThan(size.width - 40));
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      if (size.width == 1450 && size.height == 768) {
        expect(scrollable.position.maxScrollExtent, 0);
      }
      if (size.height <= 480) {
        expect(scrollable.position.maxScrollExtent, greaterThan(0));
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -120),
        );
        await tester.pumpAndSettle();
        expect(scrollable.position.pixels, greaterThan(0));
      }
      final exception = tester.takeException();
      expect(exception, isNull, reason: '$exception');
    });
  }

  for (final size in <Size>[const Size(320, 480), const Size(1440, 900)]) {
    testWidgets('Perfil se adapta a $size y se cierra sin navegar', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: EditionsPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mi perfil'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Mi perfil'), findsOneWidget);
      expect(find.text('Edición asociada'), findsOneWidget);
      expect(find.text('Sin edición seleccionada'), findsOneWidget);
      expect(find.byType(Scaffold), findsOneWidget);
      final fields = tester.widgetList<TextField>(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
      );
      expect(fields, hasLength(3));
      expect(fields.first.readOnly, isFalse);
      expect(fields.skip(1).every((field) => field.readOnly), isTrue);
      expect(find.text('Guardar'), findsOneWidget);
      expect(find.text('Cerrar'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.enterText(
        find.byType(TextField).first,
        'Nombre actualizado',
      );
      await tester.pump();
      expect(find.text('Nombre actualizado'), findsNWidgets(2));

      await tester.tap(find.byTooltip('Cerrar perfil'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Festival de Barrio'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Aceptar invitación conserva su diálogo desde el botón nuevo', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: EditionsPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();

    expect(find.text('Código de invitación'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
