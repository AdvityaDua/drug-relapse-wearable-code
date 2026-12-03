import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:health_wearable/features/ema/ema_pending_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('pending submission persists across store instances and is scoped to doctor and patient', () async {
    const first = SecureEmaPendingStore();
    const second = SecureEmaPendingStore();
    final payload = {'payload': {'submission_id': 'test-id', 'answers': {'q1': 4}}};
    await first.write('doctor1', 'patient1', payload);
    expect(await second.read('doctor1', 'patient1'), payload);
    expect(await second.read('doctor2', 'patient1'), isNull);
    expect(await second.read('doctor1', 'patient2'), isNull);
    await second.delete('doctor1', 'patient1');
    expect(await first.read('doctor1', 'patient1'), isNull);
  });
}
