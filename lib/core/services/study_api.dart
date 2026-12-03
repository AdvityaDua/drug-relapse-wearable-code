import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../constants/environment.dart';
import 'auth_client.dart';

class BackendException implements Exception {
  BackendException(this.message);
  final String message;
}
class StudyApi {
  StudyApi(this.client);
  final http.Client client;
  Future<dynamic> request(String method, String path, {Map<String, dynamic>? body, int? page}) async {
    final base = Uri.parse('${Environment.baseUrl}/$path');
    final uri = page == null ? base : base.replace(queryParameters: {'page': '$page'});
    late http.Response response;
    try {
      response = method == 'GET' ? await client.get(uri) : method == 'POST'
      ? await client.post(uri, headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
      : await client.patch(uri, headers: {'Content-Type': 'application/json'}, body: jsonEncode(body));
    } catch (_) { throw BackendException('Could not connect to the server.'); }
    if (response.statusCode < 200 || response.statusCode >= 300) throw BackendException('Server request failed (${response.statusCode}).');
    return jsonDecode(response.body);
  }
  Future<List<dynamic>> all(String path) async {
    final items = <dynamic>[];
    var page = 1;
    while (true) {
      final data = await request('GET', path, page: page);
      if (data is List) { items.addAll(data); break; }
      items.addAll(data['results'] as List);
      if (data['next'] == null) break;
      page++;
    }
    return items;
  }
  Future<Map<String, dynamic>> patientDashboard(String id) async => Map<String, dynamic>.from(await request('GET', 'data/patients/$id/dashboard/'));
  Future<List<dynamic>> records(String id) => all('data/patients/$id/records/');
  Future<void> review(String id, int record, String status, String note) async => request('POST', 'data/patients/$id/records/$record/review/', body: {'status': status, 'note': note});
  Future<List<dynamic>> studyItems(String id, String kind) => all('data/patients/$id/$kind/');
  Future<void> createStudyItem(String id, String kind, Map<String, dynamic> data) async => request('POST', 'data/patients/$id/$kind/', body: data);
  Future<void> updateStudyItem(String id, String kind, int item, Map<String, dynamic> data) async => request('PATCH', 'data/patients/$id/$kind/$item/', body: data);
}
final backendApiProvider = Provider<StudyApi>((ref) => StudyApi(ref.watch(authClientProvider)));
