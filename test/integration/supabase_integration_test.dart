import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration tests for Module 8.
/// Run with a dedicated Supabase test project:
///
/// flutter test test/integration/supabase_integration_test.dart \
///   --dart-define=SUPABASE_URL=... \
///   --dart-define=SUPABASE_ANON_KEY=... \
///   --dart-define=TEST_OWNER_EMAIL=... \
///   --dart-define=TEST_OWNER_PASSWORD=... \
///   --dart-define=TEST_EDITOR_EMAIL=... \
///   --dart-define=TEST_EDITOR_PASSWORD=... \
///   --dart-define=TEST_READER_EMAIL=... \
///   --dart-define=TEST_READER_PASSWORD=... \
///   --dart-define=TEST_OUTSIDER_EMAIL=... \
///   --dart-define=TEST_OUTSIDER_PASSWORD=...
///
/// Required demo accounts must already exist in Supabase Auth with confirmed emails.
String _env(String key) {
  const fromDefine = {
    'SUPABASE_URL': String.fromEnvironment('SUPABASE_URL'),
    'SUPABASE_ANON_KEY': String.fromEnvironment('SUPABASE_ANON_KEY'),
    'TEST_OWNER_EMAIL': String.fromEnvironment('TEST_OWNER_EMAIL'),
    'TEST_OWNER_PASSWORD': String.fromEnvironment('TEST_OWNER_PASSWORD'),
    'TEST_EDITOR_EMAIL': String.fromEnvironment('TEST_EDITOR_EMAIL'),
    'TEST_EDITOR_PASSWORD': String.fromEnvironment('TEST_EDITOR_PASSWORD'),
    'TEST_READER_EMAIL': String.fromEnvironment('TEST_READER_EMAIL'),
    'TEST_READER_PASSWORD': String.fromEnvironment('TEST_READER_PASSWORD'),
    'TEST_OUTSIDER_EMAIL': String.fromEnvironment('TEST_OUTSIDER_EMAIL'),
    'TEST_OUTSIDER_PASSWORD': String.fromEnvironment('TEST_OUTSIDER_PASSWORD'),
  };
  final value = fromDefine[key] ?? '';
  if (value.isNotEmpty) return value;
  return Platform.environment[key] ?? '';
}

Future<SupabaseClient> _clientFor(String email, String password) async {
  final client = SupabaseClient(
    _env('SUPABASE_URL'),
    _env('SUPABASE_ANON_KEY'),
  );
  await client.auth.signInWithPassword(email: email, password: password);
  return client;
}

void main() {
  final required = [
    'SUPABASE_URL',
    'SUPABASE_ANON_KEY',
    'TEST_OWNER_EMAIL',
    'TEST_OWNER_PASSWORD',
    'TEST_EDITOR_EMAIL',
    'TEST_EDITOR_PASSWORD',
    'TEST_READER_EMAIL',
    'TEST_READER_PASSWORD',
    'TEST_OUTSIDER_EMAIL',
    'TEST_OUTSIDER_PASSWORD',
  ];
  final missing = required.where((k) => _env(k).isEmpty).toList();
  final configured = missing.isEmpty;

  group('RPC / seguridad / integración (requiere Supabase)', () {
    late SupabaseClient owner;
    late SupabaseClient editor;
    late SupabaseClient reader;
    late SupabaseClient outsider;
    late String editionId;
    late String ownerId;
    late String editorId;
    late String readerId;

    setUpAll(() async {
      if (!configured) return;
      owner = await _clientFor(
        _env('TEST_OWNER_EMAIL'),
        _env('TEST_OWNER_PASSWORD'),
      );
      editor = await _clientFor(
        _env('TEST_EDITOR_EMAIL'),
        _env('TEST_EDITOR_PASSWORD'),
      );
      reader = await _clientFor(
        _env('TEST_READER_EMAIL'),
        _env('TEST_READER_PASSWORD'),
      );
      outsider = await _clientFor(
        _env('TEST_OUTSIDER_EMAIL'),
        _env('TEST_OUTSIDER_PASSWORD'),
      );
      ownerId = owner.auth.currentUser!.id;
      editorId = editor.auth.currentUser!.id;
      readerId = reader.auth.currentUser!.id;
    });

    tearDownAll(() async {
      if (!configured) return;
      await owner.auth.signOut();
      await editor.auth.signOut();
      await reader.auth.signOut();
      await outsider.auth.signOut();
    });

    test('creación de edición por RPC', () async {
      editionId = await owner.rpc(
        'create_festival_edition',
        params: {
          'p_title': 'Edición test módulo 8',
          'p_venue': 'Plaza test',
          'p_start_date': '2026-07-01',
          'p_end_date': '2026-07-03',
          'p_description': 'Creada por test de integración',
        },
      ) as String;
      expect(editionId, isNotEmpty);
    });

    test('aceptación idempotente de invitación', () async {
      final token =
          'test-token-${DateTime.now().millisecondsSinceEpoch}-abcdef123456';
      await owner.rpc(
        'create_edition_invitation',
        params: {
          'p_edition_id': editionId,
          'p_email': _env('TEST_EDITOR_EMAIL').toLowerCase(),
          'p_role': 'editor',
          'p_token': token,
        },
      );
      final first = await editor.rpc(
        'accept_edition_invitation',
        params: {'p_token': token},
      );
      final second = await editor.rpc(
        'accept_edition_invitation',
        params: {'p_token': token},
      );
      expect(first, editionId);
      expect(second, editionId);
    });

    test('cambio de rol y gasto transaccional', () async {
      // Invite and accept reader
      final readerToken =
          'test-reader-${DateTime.now().millisecondsSinceEpoch}-abcdef123456';
      await owner.rpc(
        'create_edition_invitation',
        params: {
          'p_edition_id': editionId,
          'p_email': _env('TEST_READER_EMAIL').toLowerCase(),
          'p_role': 'reader',
          'p_token': readerToken,
        },
      );
      await reader.rpc(
        'accept_edition_invitation',
        params: {'p_token': readerToken},
      );

      // Owner can change reader role to editor then back to reader.
      await owner.rpc(
        'change_edition_member_role',
        params: {
          'p_edition_id': editionId,
          'p_user_id': readerId,
          'p_role': 'editor',
        },
      );
      await owner.rpc(
        'change_edition_member_role',
        params: {
          'p_edition_id': editionId,
          'p_user_id': readerId,
          'p_role': 'reader',
        },
      );

      final expenseId = await editor.rpc(
        'save_edition_expense',
        params: {
          'p_edition_id': editionId,
          'p_title': 'Alquiler de equipo',
          'p_amount_cents': 15000,
          'p_expense_date': '2026-07-02',
          'p_category': 'equipment_rental',
          'p_paid_by': editorId,
          'p_splits': [
            {'user_id': editorId, 'amount_cents': 5000},
            {'user_id': ownerId, 'amount_cents': 5000},
            {'user_id': readerId, 'amount_cents': 5000},
          ],
        },
      );
      expect(expenseId, isNotEmpty);

      final expenseIdsBefore =
          (await editor
                  .from('expenses')
                  .select('id')
                  .eq('edition_id', editionId))
              .map((row) => row['id'] as String)
              .toSet();
      final splitsBefore =
          (await editor
                  .from('expense_splits')
                  .select('expense_id,user_id,amount_cents,selection_order')
                  .eq('edition_id', editionId))
              .map(
                (row) =>
                    '${row['expense_id']}:${row['user_id']}:${row['amount_cents']}:${row['selection_order']}',
              )
              .toSet();

      final badSplit = editor.rpc(
        'save_edition_expense',
        params: {
          'p_edition_id': editionId,
          'p_title': 'Reparto inválido',
          'p_amount_cents': 2000,
          'p_expense_date': '2026-07-02',
          'p_category': 'other',
          'p_paid_by': editorId,
          'p_splits': [
            {'user_id': editorId, 'amount_cents': 999},
            {'user_id': ownerId, 'amount_cents': 500},
            {'user_id': readerId, 'amount_cents': 500},
          ],
        },
      );
      await expectLater(badSplit, throwsA(isA<PostgrestException>()));

      final expenseIdsAfter =
          (await editor
                  .from('expenses')
                  .select('id')
                  .eq('edition_id', editionId))
              .map((row) => row['id'] as String)
              .toSet();
      final splitsAfter =
          (await editor
                  .from('expense_splits')
                  .select('expense_id,user_id,amount_cents,selection_order')
                  .eq('edition_id', editionId))
              .map(
                (row) =>
                    '${row['expense_id']}:${row['user_id']}:${row['amount_cents']}:${row['selection_order']}',
              )
              .toSet();

      expect(expenseIdsAfter, expenseIdsBefore);
      expect(splitsAfter, splitsBefore);
    });

    test('seguridad: lector no puede escribir, ajeno no accede', () async {
      await expectLater(
        reader.from('activities').insert({
          'edition_id': editionId,
          'title': 'No debería',
          'activity_date': '2026-07-01',
          'start_time': '16:00:00',
          'category': 'meeting',
          'created_by': readerId,
        }),
        throwsA(isA<PostgrestException>()),
      );

      final outsiderRows = await outsider
          .from('edition_documents')
          .select()
          .eq('edition_id', editionId);
      expect(outsiderRows, isEmpty);
    });

    test('seguridad: cuenta ajena no puede descargar documento', () async {
      final docId = '00000000-0000-4000-8000-000000000099';
      final path = '$editionId/$ownerId/$docId/presupuesto.pdf';
      final bytes = Uint8List.fromList([37, 80, 68, 70, 45, 49, 46, 52]);

      await owner.storage
          .from('festival-documents')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'application/pdf'),
          );
      await owner.from('edition_documents').insert({
        'id': docId,
        'edition_id': editionId,
        'created_by': ownerId,
        'title': 'presupuesto.pdf',
        'storage_path': path,
        'mime_type': 'application/pdf',
        'size_bytes': bytes.length,
      });

      await expectLater(
        outsider.storage.from('festival-documents').download(path),
        throwsA(anything),
      );

      await owner.from('edition_documents').delete().eq('id', docId);
      await owner.storage.from('festival-documents').remove([path]);
    });
  }, skip: configured ? false : 'Faltan variables: ${missing.join(', ')}');
}
