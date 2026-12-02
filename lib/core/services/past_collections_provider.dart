import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/environment.dart';
import 'data_service.dart';

import 'dart:io';
import 'package:path_provider/path_provider.dart';

class PastCollection {
  final int id;
  final DateTime date;
  final int readingCount;
  final String? patientId;
  final DateTime? createdAt;
  final int? dayNumber;
  final String? deviceId;
  final bool isLocalOnly;
  final String? localFilePath;
  final String? localSessionId;

  PastCollection({
    required this.id,
    required this.date,
    required this.readingCount,
    this.patientId,
    this.createdAt,
    this.dayNumber,
    this.deviceId,
    this.isLocalOnly = false,
    this.localFilePath,
    this.localSessionId,
  });

  factory PastCollection.fromJson(Map<String, dynamic> json) {
    int parsedId = 0;
    if (json['id'] is int) {
      parsedId = json['id'];
    } else if (json['id'] != null) {
      parsedId = int.tryParse(json['id'].toString()) ?? 0;
    }

    int parsedReadingCount = 0;
    if (json['reading_count'] is int) {
      parsedReadingCount = json['reading_count'];
    } else if (json['reading_count'] != null) {
      parsedReadingCount = int.tryParse(json['reading_count']?.toString() ?? '0') ?? 0;
    }

    int? parsedDay;
    if (json['day'] is int) {
      parsedDay = json['day'];
    } else if (json['day'] != null) {
      parsedDay = int.tryParse(json['day'].toString());
    }

    DateTime parsedDate;
    if (json['date'] != null) {
      parsedDate = DateTime.tryParse(json['date'].toString()) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }

    return PastCollection(
      id: parsedId,
      date: parsedDate,
      readingCount: parsedReadingCount,
      patientId: json['patient_id']?.toString() ?? json['patient']?.toString(),
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      dayNumber: parsedDay,
      deviceId: json['device_id']?.toString(),
    );
  }

  String get formattedDate => DateFormat('MMM dd, yyyy').format(date);
}



// Legacy global provider (preserved for backwards compatibility with session_manager.dart)
class PastCollectionsNotifier extends AsyncNotifier<List<PastCollection>> {
  @override
  Future<List<PastCollection>> build() async {
    return [];
  }

  Future<void> refresh() async {
    state = const AsyncValue.data([]);
  }
}

final pastCollectionsProvider = AsyncNotifierProvider<PastCollectionsNotifier, List<PastCollection>>(() {
  return PastCollectionsNotifier();
});

// Patient-scoped FutureProvider.family for fetching history specific to a patient ID
final patientPastCollectionsProvider = FutureProvider.family<List<PastCollection>, String>((ref, patientId) async {
  if (patientId.trim().isEmpty) return [];

  final dataService = ref.read(dataServiceProvider);
  List<PastCollection> collections = [];

  try {
    final data = await dataService.getPatientCollectionDays(patientId);
    collections = data.map((json) => PastCollection.fromJson(json as Map<String, dynamic>)).toList();
  } catch (e) {
    if (Environment.useMockMode) {
      collections = [
        PastCollection(id: 1, date: DateTime.now().subtract(const Duration(days: 2)), readingCount: 1248, patientId: patientId, dayNumber: 3),
      ];
    } else {
      print("[PastCollections] Cloud fetch failed, showing local only: $e");
    }
  }

  // Scan for local files
  try {
    final directory = await getApplicationDocumentsDirectory();
    final files = directory.listSync();
    
    for (var file in files) {
      if (file is File && file.path.endsWith('.csv') && file.path.contains('patient_${patientId}_session_')) {
        final filename = file.path.split('/').last;
        final sessionId = filename.split('_session_').last.replaceAll('.csv', '');
        
        final sessionTime = DateTime.fromMillisecondsSinceEpoch(int.parse(sessionId));
        
        // Check if this session date exists in cloud collections
        final cloudIndex = collections.indexWhere((c) => c.date.year == sessionTime.year && c.date.month == sessionTime.month && c.date.day == sessionTime.day);
        
        if (cloudIndex == -1) {
           final lines = await file.readAsLines();
           final rowCount = lines.length > 1 ? lines.length - 1 : 0;
           collections.add(PastCollection(
             id: int.parse(sessionId.substring(0, 8)), // pseudo-id
             date: sessionTime,
             readingCount: rowCount,
             patientId: patientId,
             isLocalOnly: true,
             localFilePath: file.path,
             localSessionId: sessionId,
           ));
        } else {
           // Link the local file to the existing cloud collection
           final existing = collections[cloudIndex];
           collections[cloudIndex] = PastCollection(
             id: existing.id,
             date: existing.date,
             readingCount: existing.readingCount,
             patientId: existing.patientId,
             createdAt: existing.createdAt,
             dayNumber: existing.dayNumber,
             deviceId: existing.deviceId,
             isLocalOnly: false, // It's in the cloud, but we ALSO have the local file
             localFilePath: file.path,
             localSessionId: sessionId,
           );
        }
      }
    }
  } catch (e) {
    print("[PastCollections] Error scanning local files: $e");
  }

  // Ensure chronological sorting: newest first -> older -> oldest
  collections.sort((a, b) => b.date.compareTo(a.date));
  return collections;
});

// Patient-scoped Last Collection Provider (returns single most recent collection)
final patientLastCollectionProvider = FutureProvider.family<PastCollection?, String>((ref, patientId) async {
  final collections = await ref.watch(patientPastCollectionsProvider(patientId).future);
  if (collections.isEmpty) return null;
  return collections.first;
});
