import 'package:festival_de_barrio/features/auth/auth_page.dart';
import 'package:festival_de_barrio/app/festival_app.dart';
import 'package:festival_de_barrio/shared/setup_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _ensureSupabase() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAll') return <String, Object>{};
        return null;
      });
  try {
    Supabase.instance.client;
  } catch (_) {
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-anon-key',
    );
  }
}

Widget _app(Widget home) => MaterialApp(home: home);

void main() {
  setUpAll(_ensureSupabase);
  // La noria del fondo gira sin fin; con "reducir movimiento" se queda
  // quieta y pumpAndSettle puede terminar.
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

  testWidgets('SetupPage muestra instrucciones de configuración', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const SetupPage()));

    expect(find.text('Conecta tu proyecto con Supabase'), findsOneWidget);
    expect(
      find.textContaining('--dart-define-from-file=.env.flutter'),
      findsOneWidget,
    );
    expect(find.textContaining('claves secretas de Stripe'), findsOneWidget);
  });

  testWidgets('AuthPage valida formulario de registro', (tester) async {
    await tester.pumpWidget(_app(const AuthPage()));
    // El formulario empieza a un tercio de la pantalla: en la ventana de
    // test (800×600) estos botones quedan por debajo del borde, así que se
    // hace scroll hasta ellos antes de pulsar, como haría un usuario.
    final registerLink = find.text('¿Nuevo en el equipo? Crear cuenta');
    await tester.ensureVisible(registerLink);
    await tester.pumpAndSettle();
    await tester.tap(registerLink);
    await tester.pumpAndSettle();

    final createButton = find.text('Crear cuenta');
    await tester.ensureVisible(createButton);
    await tester.pumpAndSettle();
    await tester.tap(createButton);
    await tester.pumpAndSettle();

    expect(find.text('Indica tu nombre.'), findsOneWidget);
    expect(
      find.text('Introduce un correo electrónico válido.'),
      findsOneWidget,
    );
    expect(
      find.text('Usa una contraseña de al menos 6 caracteres.'),
      findsOneWidget,
    );
  });

  testWidgets('AuthPage muestra mensaje de sesión caducada', (tester) async {
    await tester.pumpWidget(
      _app(const AuthPage(sessionMessage: 'Tu sesión ha caducado.')),
    );

    expect(find.text('Tu sesión ha caducado.'), findsOneWidget);
  });

  testWidgets('FestivalApp auth fields have an overlay when focused', (
    tester,
  ) async {
    await tester.pumpWidget(
      const FestivalApp(configured: true, showSplash: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextFormField).first);
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('AuthPage recuperación valida correo antes de enviar', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const AuthPage()));
    await tester.tap(find.text('He olvidado mi contraseña'));
    await tester.pumpAndSettle();

    expect(
      find.text('Introduce un correo electrónico válido.'),
      findsOneWidget,
    );
  });

  testWidgets('AuthPage recovery mode valida confirmación de contraseña', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const AuthPage(recoveryMode: true)));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nueva contraseña'),
      'abcdef',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Repite la nueva contraseña'),
      'abcdeg',
    );
    await tester.tap(find.text('Guardar contraseña'));
    await tester.pumpAndSettle();

    expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
  });
}
