import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/services/auth_service.dart';

abstract class EmaPendingStore {
  Future<Map<String, dynamic>?> read(String owner, String patient);
  Future<void> write(String owner, String patient, Map<String, dynamic> value);
  Future<void> delete(String owner, String patient);
}
class SecureEmaPendingStore implements EmaPendingStore {
  const SecureEmaPendingStore();
  static const _storage = FlutterSecureStorage();
  String _key(String owner, String patient) => 'ema_pending_${owner}_$patient';
  @override
  Future<Map<String, dynamic>?> read(String owner, String patient) async {
    final raw = await _storage.read(key: _key(owner, patient));
    if (raw == null) return null;
    return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  }
  @override
  Future<void> write(String owner, String patient, Map<String, dynamic> value) => _storage.write(key: _key(owner, patient), value: jsonEncode(value));
  @override
  Future<void> delete(String owner, String patient) => _storage.delete(key: _key(owner, patient));
}
final emaPendingStoreProvider = Provider<EmaPendingStore>((ref) => const SecureEmaPendingStore());
final emaOwnerIdProvider = Provider<String?>((ref) => ref.watch(authProvider).user?.id.toString());
