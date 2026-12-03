import 'package:supabase_flutter/supabase_flutter.dart';

class AgendaRepository {
  AgendaRepository(this.db);
  final SupabaseClient db;
  Future<List<Map<String, dynamic>>> list(String editionId) async =>
      List<Map<String, dynamic>>.from(
        await db
            .from('activities')
            .select()
            .eq('edition_id', editionId)
            .order('activity_date')
            .order('start_time'),
      );
  Future<void> save(Map<String, dynamic> item, {String? id}) async {
    if (id == null) {
      await db.from('activities').insert({
        ...item,
        'created_by': db.auth.currentUser!.id,
      });
    } else {
      final updated = await db
          .from('activities')
          .update(item)
          .eq('id', id)
          .select('id');
      if (updated.isEmpty) {
        throw Exception(
          'La actividad no se actualizó: puede que ya no exista o no tengas permiso para modificarla.',
        );
      }
    }
  }

  Future<void> delete(String id) => db.from('activities').delete().eq('id', id);
}
