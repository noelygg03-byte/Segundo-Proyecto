import 'package:supabase_flutter/supabase_flutter.dart';

class ContributionRepository {
  ContributionRepository(this.db);
  final SupabaseClient db;

  Future<List<Map<String, dynamic>>> forEdition(String editionId) async =>
      List<Map<String, dynamic>>.from(
        await db
            .from('edition_contributions')
            .select('user_id,amount_cents,status')
            .eq('edition_id', editionId),
      );

  Future<String> createCheckout({
    required String editionId,
    required String expenseId,
  }) async {
    final response = await db.functions.invoke(
      'stripe-checkout-session',
      body: {'edition_id': editionId, 'expense_id': expenseId},
    );
    final data = response.data;
    if (data is! Map || data['url'] is! String) {
      throw StateError('La respuesta del servicio de pago no es válida.');
    }
    final uri = Uri.tryParse(data['url'] as String);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw StateError('El enlace de pago no es válido.');
    }
    return uri.toString();
  }
}
