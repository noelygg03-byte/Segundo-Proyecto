import 'package:supabase_flutter/supabase_flutter.dart';

class ExpenseRepository {
  ExpenseRepository(this.db);
  final SupabaseClient db;
  Future<List<Map<String, dynamic>>> list(String editionId) async =>
      List<Map<String, dynamic>>.from(
        await db
            .from('expenses')
            .select()
            .eq('edition_id', editionId)
            .order('expense_date', ascending: false),
      );
  Future<List<Map<String, dynamic>>> balances(String editionId) async =>
      List<Map<String, dynamic>>.from(
        await db.from('edition_balances').select().eq('edition_id', editionId),
      );
  Future<List<Map<String, dynamic>>> splits(String expenseId) async =>
      List<Map<String, dynamic>>.from(
        await db
            .from('expense_splits')
            .select('user_id,amount_cents')
            .eq('expense_id', expenseId),
      );
  Future<String> save({
    required String editionId,
    required String title,
    required int cents,
    required DateTime date,
    required String category,
    required String paidBy,
    required List<Map<String, dynamic>> splits,
    String? expenseId,
  }) async => await db.rpc(
    'save_edition_expense',
    params: {
      'p_edition_id': editionId,
      'p_title': title,
      'p_amount_cents': cents,
      'p_expense_date': date.toIso8601String().substring(0, 10),
      'p_category': category,
      'p_paid_by': paidBy,
      'p_splits': splits,
      'p_expense_id': expenseId,
    },
  ) as String;
  Future<void> delete(String editionId, String id) => db.rpc(
    'delete_edition_expense',
    params: {'p_edition_id': editionId, 'p_expense_id': id},
  );
}
