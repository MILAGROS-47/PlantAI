import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StorageService {
  final SupabaseClient _client = Supabase.instance.client;
  static const String _bucket = 'detections';

  Future<String> uploadDetectionImage(XFile imageFile, String userId) async {
    final fileName = '$userId/${DateTime.now().millisecondsSinceEpoch}.jpg';
    final file = File(imageFile.path);

    await _client.storage.from(_bucket).upload(fileName, file);

    return _client.storage.from(_bucket).getPublicUrl(fileName);
  }

  Future<String> uploadProfilePhoto(XFile imageFile, String userId) async {
    final fileName = '$userId/perfil_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _client.storage.from(_bucket).upload(fileName, File(imageFile.path));
    return _client.storage.from(_bucket).getPublicUrl(fileName);
  }

  Future<void> deleteDetectionImage(String publicUrl) async {
    const marca = '/object/public/$_bucket/';
    final i = publicUrl.indexOf(marca);
    if (i < 0) return;
    var ruta = publicUrl.substring(i + marca.length);
    final corte = ruta.indexOf('?');
    if (corte >= 0) ruta = ruta.substring(0, corte);
    if (ruta.isEmpty) return;
    await _client.storage.from(_bucket).remove([Uri.decodeComponent(ruta)]);
  }
}