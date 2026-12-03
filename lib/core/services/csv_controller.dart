import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:csv/csv.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/ppg_smoother.dart';

class CsvController extends Notifier<List<List<dynamic>>> {
  bool _headersAdded = false;
  final PpgSmoother _ppgSmoother = PpgSmoother();

  @override
  List<List<dynamic>> build() {
    return [];
  }

  List<List<dynamic>> get rows => state;

  Future<File> getSessionFile(String patientId, String sessionId) async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}/patient_${patientId}_session_${sessionId}.csv');
  }

  Future<void> initializeSessionFile(String patientId, String sessionId) async {
    final file = await getSessionFile(patientId, sessionId);
    _headersAdded = false;
    _ppgSmoother.reset();
    if (await file.exists()) {
      final csvString = await file.readAsString();
      final csvDecoder = Csv(dynamicTyping: true);
      final decodedRows = csvDecoder.decode(csvString);
      
      if (decodedRows.isNotEmpty) {
        // Keep header row
        final List<List<dynamic>> validRows = [decodedRows.first];
        
        // Filter out corrupted data rows (e.g. duplicate headers, invalid timestamps)
        for (int i = 1; i < decodedRows.length; i++) {
          final row = decodedRows[i];
          if (row.isNotEmpty && int.tryParse(row[0].toString()) != null) {
            validRows.add(row);
          }
        }
        
        state = validRows;
        _headersAdded = true;
      } else {
        state = [];
      }
    } else {
      state = [];
    }
  }

  Future<bool> appendAndVerifyData(String patientId, String sessionId, String rawCsvData) async {
    if (rawCsvData.trim().isEmpty) {
      // No data received from wearable — report failure so the UI can notify the user
      print("[CSV] appendAndVerifyData: rawCsvData is empty, returning false.");
      return false;
    }
    print("[CSV] appendAndVerifyData: received ${rawCsvData.length} chars of CSV data.");

    final file = await getSessionFile(patientId, sessionId);
    final sizeBefore = await file.exists() ? await file.length() : 0;

    // Parse the new data to filter duplicates
    final csvDecoder = Csv(dynamicTyping: true);
    final incomingRows = csvDecoder.decode(rawCsvData);
    if (incomingRows.isEmpty) return true;

    // Find the last timestamp in the existing file
    final lastTimestamp = await getLastTimestampFromFile(file);

    // Filter incoming rows
    List<List<dynamic>> rowsToAppend = [];
    
    final fallbackHeaders = ['time', 'gsr', 'bodyTemp', 'hr', 'validHR', 'spo2', 'validSPO2', 'lsm6dsox_accel_x', 'lsm6dsox_accel_y', 'lsm6dsox_accel_z', 'lsm6dsox_gyro_x', 'lsm6dsox_gyro_y', 'lsm6dsox_gyro_z', 'lsm6dsox_temp'];

    // Check if the first row is a header
    final firstRow = incomingRows.first;
    bool isFirstRowHeader = false;
    if (firstRow.isNotEmpty && num.tryParse(firstRow.first.toString()) == null) {
      isFirstRowHeader = true;
    }

    bool useOneToOneMapping = !isFirstRowHeader;
    
    // Legacy Firmware Bug Fix: If the header claims 34 columns but data only has 14
    if (isFirstRowHeader && incomingRows.length > 1) {
       final firstDataRow = incomingRows.firstWhere((r) => r.isNotEmpty && num.tryParse(r.first.toString()) != null, orElse: () => []);
       if (firstDataRow.isNotEmpty && firstRow.length != firstDataRow.length) {
          useOneToOneMapping = true;
       }
    }

    // Target indices to map from incoming row to fallbackHeaders
    List<int> dynamicIndices = [];
    if (!useOneToOneMapping) {
       for (String expectedHeader in fallbackHeaders) {
          int index = firstRow.indexWhere((h) {
             String cleanH = h.toString().trim().toLowerCase();
             return cleanH == expectedHeader.toLowerCase() || 
                    (cleanH == 'timestamp' && expectedHeader == 'time') ||
                    cleanH.replaceAll('_', '') == expectedHeader.toLowerCase().replaceAll('_', '');
          });
          dynamicIndices.add(index);
       }
    } else {
       // Assume ordered 14 columns
       dynamicIndices = List.generate(fallbackHeaders.length, (index) => index);
    }

    // Determine starting index
    int startIndex = isFirstRowHeader ? 1 : 0;

    // If file doesn't exist, we must write the header first
    if (!await file.exists()) {
      rowsToAppend.add(fallbackHeaders);
    }

    for (int i = startIndex; i < incomingRows.length; i++) {
      final row = incomingRows[i];
      if (row.isEmpty) continue;
      
      // Clean and parse the timestamp column (index 0)
      final timestampStr = row[0].toString().replaceAll(RegExp(r'[^\d]'), '');
      final timestamp = int.tryParse(timestampStr);

      if (timestamp != null && timestamp > 0) {
        if (lastTimestamp == null || timestamp > lastTimestamp) {
          // Extract and clean only the targeted columns
          List<dynamic> cleanRow = [];
          for (int i = 0; i < dynamicIndices.length; i++) {
             int idx = dynamicIndices[i];
             String targetHeader = fallbackHeaders[i];
             
             if (idx >= 0 && idx < row.length) {
                // Strip out garbage like '0lZ'
                final valStr = row[idx].toString().replaceAll(RegExp(r'[^\d.\-]'), '');
                num? val = num.tryParse(valStr);
                
                if (targetHeader == 'hr') {
                   val = _ppgSmoother.smoothHR(val) ?? 0;
                } else if (targetHeader == 'spo2') {
                   val = _ppgSmoother.smoothSPO2(val) ?? 0;
                } else {
                   val = val ?? 0;
                }
                cleanRow.add(val);
             } else {
                cleanRow.add(0);
             }
          }
          rowsToAppend.add(cleanRow);
        }
      } else {
        // Discard row: First column is not a valid timestamp (likely a duplicate header, corrupted chunk, or garbage)
        print("[CSV] Discarding invalid row: ${row.isNotEmpty ? row[0] : 'empty'}");
      }
    }

    if (rowsToAppend.isEmpty || (rowsToAppend.length == 1 && !await file.exists() && isFirstRowHeader)) {
      // Nothing new to write
      return true;
    }

    // Encode filtered rows to CSV
    final csvEncoder = Csv();
    final csvString = csvEncoder.encode(rowsToAppend);

    String prefix = "";
    if (await file.exists()) {
      final existingContent = await file.readAsString();
      if (existingContent.isNotEmpty && !existingContent.endsWith('\n') && !existingContent.endsWith('\r')) {
        prefix = "\n";
      }
    }

    // Open file in append mode and write
    final iosMode = await file.exists() ? FileMode.append : FileMode.write;
    await file.writeAsString(prefix + csvString, mode: iosMode, flush: true);

    // Verification: ensure file size increased
    final sizeAfter = await file.length();
    if (sizeAfter <= sizeBefore) {
      return false; // Verification failed
    }

    // Refresh memory rows
    final allContent = await file.readAsString();
    final decodedRowsState = csvDecoder.decode(allContent);
    
    if (decodedRowsState.isNotEmpty) {
      final List<List<dynamic>> validRows = [decodedRowsState.first];
      for (int i = 1; i < decodedRowsState.length; i++) {
        final row = decodedRowsState[i];
        if (row.isNotEmpty && int.tryParse(row[0].toString()) != null) {
          validRows.add(row);
        }
      }
      state = validRows;
      _headersAdded = true;
    } else {
      state = [];
      _headersAdded = false;
    }

    return true;
  }

  Future<int?> getLastTimestampFromFile(File file) async {
    if (!await file.exists()) return null;
    try {
      final csvDecoder = Csv(dynamicTyping: true);
      final content = await file.readAsString();
      final allRows = csvDecoder.decode(content);
      if (allRows.length <= 1) return null;
      
      // Loop from the bottom up to find the first valid timestamp
      for (int i = allRows.length - 1; i >= 1; i--) {
        final row = allRows[i];
        if (row.isNotEmpty) {
          final ts = int.tryParse(row[0].toString());
          if (ts != null) return ts;
        }
      }
    } catch (_) {}
    return null;
  }

  void addCsvChunk(String chunk) {
    // Legacy support (optional)
    final csvDecoder = Csv(dynamicTyping: true);
    List<List<dynamic>> parsedChunk = csvDecoder.decode(chunk);
    if (parsedChunk.isEmpty) return;

    final updated = List<List<dynamic>>.from(state);
    if (parsedChunk.first.contains('time') || parsedChunk.first.contains('timestamp')) {
      if (!_headersAdded) {
        updated.add(parsedChunk.first);
        _headersAdded = true;
      }
      parsedChunk.removeAt(0);
    }

    updated.addAll(parsedChunk);
    state = updated;
  }

  void clear() {
    state = [];
    _headersAdded = false;
    _ppgSmoother.reset();
  }

  Future<String> downloadCsv(String patientId, String sessionId) async {
    final file = await getSessionFile(patientId, sessionId);
    if (!await file.exists()) {
      throw Exception("No session CSV file exists to download.");
    }
    
    final xfile = XFile(file.path, name: file.path.split('/').last, mimeType: 'text/csv');
    if (kIsWeb) {
      await xfile.saveTo(xfile.name);
    } else {
      await Share.shareXFiles([xfile], text: 'Downloading CSV...');
    }
    return file.path;
  }

  Future<void> shareCsv(String patientId, String sessionId) async {
    final file = await getSessionFile(patientId, sessionId);
    if (!await file.exists()) {
      throw Exception("No session CSV file exists to share.");
    }

    final xfile = XFile(file.path, name: file.path.split('/').last, mimeType: 'text/csv');
    await Share.shareXFiles(
      [xfile], 
      text: 'Session Data for Patient $patientId'
    );
  }
}
