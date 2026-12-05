import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Foto de perfil: el archivo vive en el bucket privado «avatars», dentro
/// de la carpeta del usuario, y su ruta en `profiles.avatar_path`.
class AvatarRepository {
  AvatarRepository(this.client);

  final SupabaseClient client;

  static const _bucket = 'avatars';
  static const maxBytes = 5 * 1024 * 1024;

  /// Las URL firmadas duran un día; se piden de nuevo al abrir la app.
  static const _urlSeconds = 60 * 60 * 24;

  Future<String?> _currentPath() async {
    final user = client.auth.currentUser;
    if (user == null) return null;
    final row = await client
        .from('profiles')
        .select('avatar_path')
        .eq('id', user.id)
        .maybeSingle();
    final path = row?['avatar_path'];
    return path is String && path.isNotEmpty ? path : null;
  }

  /// URL para mostrar la foto del usuario actual, o null si no tiene.
  Future<String?> loadAvatarUrl() async {
    final path = await _currentPath();
    if (path == null) return null;
    return client.storage.from(_bucket).createSignedUrl(path, _urlSeconds);
  }

  /// Abre el selector de imágenes y sube la elegida. Devuelve la URL nueva,
  /// o null si se cancela.
  Future<String?> pickAndUpload() async {
    final user = client.auth.currentUser;
    if (user == null) {
      throw StateError('Inicia sesión para cambiar la foto.');
    }
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const FormatException('La foto debe ocupar como mucho 5 MB.');
    }
    final ext = file.extension?.toLowerCase() ?? '';
    final mime = switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => '',
    };
    if (mime.isEmpty) {
      throw const FormatException('Usa una imagen JPG, PNG o WEBP.');
    }

    final oldPath = await _currentPath();
    // Nombre nuevo en cada cambio: así nunca se ve una foto antigua en caché.
    final path =
        '${user.id}/${DateTime.now().millisecondsSinceEpoch}.${ext == 'jpeg' ? 'jpg' : ext}';
    final storage = client.storage.from(_bucket);
    await storage.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: mime),
    );
    try {
      await client
          .from('profiles')
          .update({'avatar_path': path})
          .eq('id', user.id);
    } catch (_) {
      // Si no se pudo guardar la ruta, no se deja el archivo suelto.
      await storage.remove([path]);
      rethrow;
    }
    if (oldPath != null && oldPath != path) {
      try {
        await storage.remove([oldPath]);
      } catch (_) {
        // La foto antigua no es importante: la nueva ya está guardada.
      }
    }
    return storage.createSignedUrl(path, _urlSeconds);
  }

  /// Quita la foto: vacía la ruta y borra el archivo.
  Future<void> remove() async {
    final user = client.auth.currentUser;
    if (user == null) return;
    final oldPath = await _currentPath();
    await client
        .from('profiles')
        .update({'avatar_path': null})
        .eq('id', user.id);
    if (oldPath != null) {
      try {
        await client.storage.from(_bucket).remove([oldPath]);
      } catch (_) {
        // Sin la ruta en el perfil, el archivo ya no se muestra.
      }
    }
  }
}

/// Mensaje legible para los errores al cambiar la foto.
String avatarErrorMessage(Object error) {
  if (error is FormatException) return error.message;
  if (error is StorageException) {
    final status = error.statusCode ?? '';
    if (status == '413') return 'La foto debe ocupar como mucho 5 MB.';
    return 'No se pudo subir la foto. Inténtalo de nuevo.';
  }
  return 'No se pudo cambiar la foto. Inténtalo de nuevo.';
}
