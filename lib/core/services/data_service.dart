import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import '../constants/environment.dart';
import '../models/patient.dart';
import 'auth_client.dart';

class DataService {
  final http.Client client;
  DataService(this.client);

  final List<String> fallbackHeaders = [
    'time', 'gsr', 'bodyTemp', 'hr', 'validHR', 'spo2', 'validSPO2',
    'lsm6dsox_accel_x', 'lsm6dsox_accel_y', 'lsm6dsox_accel_z',
    'lsm6dsox_gyro_x', 'lsm6dsox_gyro_y', 'lsm6dsox_gyro_z',
    'lsm6dsox_temp'
  ];
  // _getToken removed as AuthClient handles it

  /// Fetches registered patients from the backend server
  Future<List<Patient>> getPatients() async {
    try {
      final response = await client.get(
        Uri.parse('${Environment.baseUrl}/auth/patients/'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => Patient.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load patients (${response.statusCode})');
      }
    } catch (e) {
      rethrow;
    }
  }

  /// Creates a new patient on the backend server
  Future<Patient> createPatient({
    required String name,
    String? dateOfBirth,
    String? gender,
    String? deviceId,
    String? substanceType,
    String? diagnosisNotes,
    String? notes,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };

    final bodyMap = <String, dynamic>{
      'name': name,
      if (dateOfBirth != null && dateOfBirth.isNotEmpty) 'date_of_birth': dateOfBirth,
      if (gender != null && gender.isNotEmpty) 'gender': gender,
      if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
      if (substanceType != null && substanceType.isNotEmpty) 'substance_type': substanceType,
      if (diagnosisNotes != null && diagnosisNotes.isNotEmpty) 'diagnosis_notes': diagnosisNotes,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    };

    final response = await client.post(
      Uri.parse('${Environment.baseUrl}/auth/patients/'),
      headers: headers,
      body: jsonEncode(bodyMap),
    );

    if (response.statusCode == 201) {
      final Map<String, dynamic> data = jsonDecode(response.body);
      return Patient.fromJson(data);
    } else {
      String errorMessage = 'Failed to create patient (${response.statusCode})';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final errors = <String>[];
          decoded.forEach((key, value) {
            if (value is List) {
              errors.add('$key: ${value.join(', ')}');
            } else {
              errors.add('$key: $value');
            }
          });
          if (errors.isNotEmpty) {
            errorMessage = errors.join('\n');
          }
        }
      } catch (_) {}
      throw Exception(errorMessage);
    }
  }

  /// Deletes a patient from the backend server
  Future<bool> deletePatient(String patientId) async {
    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };

      final response = await client.delete(
        Uri.parse('${Environment.baseUrl}/auth/patients/$patientId/'),
        headers: headers,
      );

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      return false;
    }
  }

  /// Updates a patient's device assignment
  Future<Patient> updatePatientDevice(String patientId, String deviceId) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };

    final response = await client.put(
      Uri.parse('${Environment.baseUrl}/auth/patients/$patientId/'),
      headers: headers,
      body: jsonEncode({'device_id': deviceId}),
    );

    if (response.statusCode == 200) {
      return Patient.fromJson(jsonDecode(response.body));
    } else {
      throw Exception('Failed to update patient device (${response.statusCode})');
    }
  }

  /// Fetches raw collection days JSON for a patient
  Future<List<dynamic>> getPatientCollectionDays(String patientId) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };

    final response = await client.get(
      Uri.parse('${Environment.baseUrl}/data/patients/$patientId/days/'),
      headers: headers,
    ).timeout(const Duration(seconds: 10));

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as List<dynamic>;
    } else {
      throw Exception('Failed to load collections (${response.statusCode})');
    }
  }

  static const Map<String, String> headerAliases = {
    'timestamp': 'time',
    'time': 'time',
    'gsr': 'gsr',
    'bodytemp': 'bodyTemp',
    'body_temp': 'bodyTemp',
    'heartrate': 'hr',
    'heart_rate': 'hr',
    'hr': 'hr',
    'hrvalid': 'validHR',
    'validhr': 'validHR',
    'valid_hr': 'validHR',
    'spo2': 'spo2',
    'spo2valid': 'validSPO2',
    'validspo2': 'validSPO2',
    'valid_spo2': 'validSPO2',
    'lsm6dsox_accel_x': 'lsm6dsox_accel_x',
    'accelx': 'lsm6dsox_accel_x',
    'lsm6dsox_accel_y': 'lsm6dsox_accel_y',
    'accely': 'lsm6dsox_accel_y',
    'lsm6dsox_accel_z': 'lsm6dsox_accel_z',
    'accelz': 'lsm6dsox_accel_z',
    'lsm6dsox_gyro_x': 'lsm6dsox_gyro_x',
    'gyrox': 'lsm6dsox_gyro_x',
    'lsm6dsox_gyro_y': 'lsm6dsox_gyro_y',
    'gyroy': 'lsm6dsox_gyro_y',
    'lsm6dsox_gyro_z': 'lsm6dsox_gyro_z',
    'gyroz': 'lsm6dsox_gyro_z',
    'lsm6dsox_temp': 'lsm6dsox_temp',
  };

  /// Normalizes any raw header string to its canonical backend field name.
  String? normalizeHeader(String rawHeader) {
    final clean = rawHeader.trim();
    final lower = clean.toLowerCase();
    return headerAliases[lower];
  }

  /// Parses raw CSV data into a list of JSON objects with backend-normalized keys
  List<Map<String, dynamic>> parseCsv(String rawCsvData) => _parseCsv(rawCsvData);

  List<Map<String, dynamic>> _parseCsv(String rawCsvData) {
    if (rawCsvData.trim().isEmpty) return [];

    final csvDecoder = Csv(dynamicTyping: true);
    final rows = csvDecoder.decode(rawCsvData);
    if (rows.isEmpty) return [];

    List<String> rawHeaders = [];
    int startIndex = 0;

    final firstRowStr = rows.first.map((e) => e.toString().trim()).toList();
    bool isHeaderRow = firstRowStr.any((h) => normalizeHeader(h) == 'time') ||
        (firstRowStr.isNotEmpty && num.tryParse(firstRowStr.first) == null);

    bool ignoreMismatchedHeader = false;
    if (isHeaderRow && rows.length > 1) {
       final firstDataRow = rows.firstWhere((r) => r.isNotEmpty && num.tryParse(r.first.toString()) != null, orElse: () => []);
       if (firstDataRow.isNotEmpty && firstRowStr.length != firstDataRow.length) {
          ignoreMismatchedHeader = true;
       }
    }

    if (isHeaderRow) {
      startIndex = 1;
      if (ignoreMismatchedHeader) {
         rawHeaders = fallbackHeaders;
      } else {
         rawHeaders = firstRowStr;
      }
    } else {
      rawHeaders = fallbackHeaders;
    }

    final List<String?> normalizedHeaders = rawHeaders
        .map((h) => normalizeHeader(h) ?? (fallbackHeaders.contains(h.trim()) ? h.trim() : null))
        .toList();

    List<Map<String, dynamic>> parsedData = [];
    for (int i = startIndex; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;
      
      // Basic check to ensure it looks like a valid row
      if (row[0] is! num && int.tryParse(row[0].toString()) == null) continue;

      Map<String, dynamic> rowMap = {};
      for (int j = 0; j < normalizedHeaders.length && j < row.length; j++) {
        final key = normalizedHeaders[j];
        if (key == null || !fallbackHeaders.contains(key)) continue;

        var value = row[j];
        if (value != null && value.toString().trim() != '') {
          if (value is String) {
            // Strip out non-numeric characters (except . and -) to handle BLE noise like '0lZ'
            final cleanStr = value.replaceAll(RegExp(r'[^\d.\-]'), '');
            final numVal = num.tryParse(cleanStr);
            if (numVal != null) {
              rowMap[key] = numVal;
            }
          } else if (value is num) {
            rowMap[key] = value;
          }
        }
      }
      if (rowMap.containsKey('time')) {
        parsedData.add(rowMap);
      }
    }

    return parsedData;
  }

  /// Gets or creates a DataCollectionDay for the session date, then uploads the parsed data
  Future<bool> uploadData(String rawCsvData, {String? patientId, DateTime? collectionDate, String? sessionId}) async {
    try {
      if (patientId == null || patientId.isEmpty || sessionId == null || sessionId.isEmpty || collectionDate == null) return false;
      final rows = Csv(dynamicTyping: true).decode(rawCsvData);
      if (rows.length < 2) return false;
      final headers = rows.first.map((value) => normalizeHeader(value.toString())).toList();
      if (headers.contains(null) || !headers.contains('time') || headers.toSet().length != headers.length) return false;
      final readings = <Map<String, dynamic>>[];
      for (final row in rows.skip(1)) {
        if (row.length != headers.length) return false;
        final reading = <String, dynamic>{};
        for (var index = 0; index < row.length; index++) {
          final value = row[index];
          if (value == null || value.toString().trim().isEmpty) continue;
          final number = value is num ? value : num.tryParse(value.toString());
          if (number == null || !number.isFinite) return false;
          reading[headers[index]!] = number;
        }
        final timestamp = reading['time'];
        if (timestamp is! int || timestamp < 946684800 || timestamp > 4102444800) return false;
        readings.add(reading);
      }
      final headersHttp = {'Content-Type': 'application/json'};
      final dayResponse = await client.post(
        Uri.parse('${Environment.baseUrl}/data/patients/$patientId/days/'),
        headers: headersHttp,
        body: jsonEncode({'date': DateFormat('yyyy-MM-dd').format(collectionDate)}),
      );
      if (dayResponse.statusCode != 200 && dayResponse.statusCode != 201) return false;
      final dayId = jsonDecode(dayResponse.body)['id'];
      // Each stable local row has its own receipt. Retries cannot duplicate it,
      // and appending more rows never changes the payload for an earlier key.
      for (var i = 0; i < readings.length; i++) {
        final response = await client.post(
          Uri.parse('${Environment.baseUrl}/data/patients/$patientId/mobile-upload/'),
          headers: headersHttp,
          body: jsonEncode({'collection_day': dayId, 'batch_key': 'session:$sessionId:row:${i + 1}', 'readings': [readings[i]]}),
        );
        if (response.statusCode != 200 && response.statusCode != 201) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Downloads a collection from the server to a local CSV file.
  Future<String?> downloadCloudCollection(String patientId, int collectionDayId) async {
    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };

      final response = await client.get(
        Uri.parse('${Environment.baseUrl}/data/patients/$patientId/days/$collectionDayId/download/'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        final List<dynamic> readings = jsonDecode(response.body);
        if (readings.isEmpty) return null;

        // Convert JSON back to CSV string using fallbackHeaders
        List<List<dynamic>> csvData = [];
        csvData.add(fallbackHeaders); // Header row

        for (var reading in readings) {
          List<dynamic> row = [];
          for (var header in fallbackHeaders) {
            row.add(reading[header] ?? '');
          }
          csvData.add(row);
        }

        final csvEncoder = Csv();
        final csvString = csvEncoder.encode(csvData);
        
        // Save to local file
        final directory = await getApplicationDocumentsDirectory();
        // Use a pseudo-session ID based on the first reading time
        final firstTime = readings.first['time'];
        final sessionId = '${firstTime}000'; // pseudo millis
        final file = File('${directory.path}/patient_${patientId}_session_$sessionId.csv');
        
        await file.writeAsString(csvString);
        print("[DataService] ✅ Downloaded and saved cloud collection to ${file.path}");
        return sessionId;
      }
      return null;
    } catch (e) {
      print("[DataService] ❌ Download exception: $e");
      return null;
    }
  }
}
final dataServiceProvider = Provider<DataService>((ref) {
  final client = ref.watch(authClientProvider);
  return DataService(client);
});
