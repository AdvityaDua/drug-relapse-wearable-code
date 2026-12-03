import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:health_wearable/core/services/data_service.dart';

void main() {
  test('uses stable per-row receipts and never clears existing cloud data', () async {
    final requests = <http.Request>[];
    final service = DataService(MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/days/')) return http.Response('{"id":9}', 200);
      return http.Response('{"count":1}', 201);
    }));
    const csv = 'time,hr,validHR\n1767225600,72,1\n1767225600,73,1\n';
    for (var i = 0; i < 2; i++) {
      expect(await service.uploadData(csv, patientId: '2', sessionId: '123', collectionDate: DateTime(2026, 1, 1)), isTrue);
    }
    final uploads = requests.where((r) => r.url.path.endsWith('/mobile-upload/')).toList();
    expect(uploads.length, 4);
    expect(uploads.every((r) => !r.url.queryParameters.containsKey('clear')), isTrue);
    final keys = uploads.map((r) => jsonDecode(r.body)['batch_key']).toList();
    expect(keys, ['session:123:row:1', 'session:123:row:2', 'session:123:row:1', 'session:123:row:2']);
  });
  test('rejects incompatible sensor fields without making a request', () async {
    var called = false;
    final service = DataService(MockClient((_) async { called = true; return http.Response('', 500); }));
    expect(await service.uploadData('time,bno055_euler_heading\n1767225600,3\n', patientId: '2', sessionId: '1', collectionDate: DateTime(2026)), isFalse);
    expect(called, isFalse);
  });
}
