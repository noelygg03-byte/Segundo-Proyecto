import 'package:flutter/material.dart';

class SetupPage extends StatelessWidget {
  const SetupPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.festival_rounded,
                    size: 42,
                    color: Color(0xFF176B5B),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Conecta tu proyecto con Supabase',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Configura la URL del proyecto y la clave pública (anon/publishable) en .env.flutter. No pongas claves secretas de Stripe ni la service_role key en Flutter.',
                  ),
                  const SizedBox(height: 20),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F6F2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const SelectableText(
                      'flutter run -d chrome --web-port=56627 --dart-define-from-file=.env.flutter',
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Antes, aplica las migraciones de supabase/migrations y configura Auth en el proyecto Supabase.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
