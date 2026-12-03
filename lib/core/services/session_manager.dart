import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/patient.dart';
import 'providers.dart';
import 'data_service.dart';
import '../constants/commands.dart';
import 'auth_service.dart';
import 'past_collections_provider.dart';

enum DataCollectionState {
  idle,
  checkingConnection,
  ready,
  starting,
  collecting,
  stopping,
  finalSync,
  completed,
  error
}

class SessionManager extends Notifier<DataCollectionState> {
  Patient? currentPatient;
  String? sessionId;
  DateTime? startTime;
  DateTime? endTime;
  

  Duration? plannedDuration;
  Duration? actualDuration;

  int syncCount = 0;
  DateTime? lastSyncTime;

  Timer? _sessionTimer;
  Timer? _syncTimer;
  
  bool _isSyncing = false;
  bool get isSyncInProgress => _isSyncing;
  Completer<void>? _syncCompleter;

  @override
  DataCollectionState build() {
    // Listen to connection state changes
    ref.listen(connectionStateProvider, (previous, next) {
      final isConnected = next.value ?? false;
      _onConnectionChanged(isConnected);
    });
    return DataCollectionState.idle;
  }

  Future<void> _onConnectionChanged(bool isConnected) async {
    if (isConnected) {
      final bleService = ref.read(wearableServiceProvider);
      final status = await bleService.readStatus();
      if (status != null && status['isCollecting'] == true) {
        final patientId = status['patientId'] as String?;
        if (patientId != null) {
          // Restore state
          final patients = await ref.read(patientsListProvider.future);
          final matchedPatient = patients.firstWhere((p) => p.id == patientId, orElse: () => Patient(id: patientId, name: 'Unknown (Restored)'));
          
          ref.read(patientProvider.notifier).setPatient(matchedPatient);
          currentPatient = matchedPatient;
          
          if (state != DataCollectionState.collecting) {
             state = DataCollectionState.collecting;
             sessionId = DateTime.now().millisecondsSinceEpoch.toString();
             startTime = DateTime.now();
             
             final isMock = bleService.isMock;
             final syncInterval = isMock ? const Duration(seconds: 15) : const Duration(minutes: 15);
             
             _syncTimer?.cancel();
             _syncTimer = Timer.periodic(syncInterval, (timer) async {
               if (!isMock) syncCount++;
               try {
                 await synchronizeData(silent: true, isFinalSync: false);
               } catch (_) {}
             });
             print("[SESSION] Restored collection state for patient: $patientId");
          }
        }
      }
    } else {
      _syncTimer?.cancel();
      print("[SESSION] Device disconnected, sync timer paused.");
    }
  }

  void reset() {
    state = DataCollectionState.idle;
    plannedDuration = null;
    actualDuration = null;
    startTime = null;
    endTime = null;
    sessionId = null;
    syncCount = 0;
    lastSyncTime = null;
    ref.read(csvControllerProvider.notifier).clear();
  }

  void setPatient(Patient patient) {
    currentPatient = patient;
  }

  Future<void> startSession({Duration duration = const Duration(hours: 24), Patient? patient}) async {
    state = DataCollectionState.starting;
    
    if (patient != null) {
      currentPatient = patient;
    }

    if (currentPatient == null) {
      state = DataCollectionState.error;
      print("Failed to start session: No explicit valid patient provided.");
      return;
    }

    plannedDuration = duration;
    sessionId = DateTime.now().millisecondsSinceEpoch.toString();
    syncCount = 0;
    lastSyncTime = null;

    final targetPatientId = currentPatient!.id;
    final targetSessionId = sessionId!;

    try {
      // Initialize/clear the CSV file in CsvController for this session
      await ref.read(csvControllerProvider.notifier).initializeSessionFile(targetPatientId, targetSessionId);

      final bleService = ref.read(wearableServiceProvider);

      // Await start command confirmation
      await bleService.writeCommand(BleCommands.startCollection, utf8.encode(targetPatientId));
      
      // Delay to ensure hardware is fully started
      await Future.delayed(const Duration(milliseconds: 500));

      startTime = DateTime.now();
      state = DataCollectionState.collecting;

      final isMock = bleService.isMock;
      final syncInterval = isMock ? const Duration(seconds: 15) : const Duration(minutes: 15);

      // 15-minute recurring sync timer
      _syncTimer = Timer.periodic(syncInterval, (timer) async {
        if (!isMock) syncCount++;
        try {
          await synchronizeData(silent: true, isFinalSync: false);
        } catch (_) {}
      });

      // Session auto-stop timer
      _sessionTimer = Timer(plannedDuration!, () {
        stopSession();
      });
      
    } catch (e) {
      state = DataCollectionState.error;
      print("Failed to start session: $e");

      // Clean up ONLY the failed session's CSV file and in-memory state if BLE or hardware start failed
      try {
        final csvController = ref.read(csvControllerProvider.notifier);
        final failedFile = await csvController.getSessionFile(targetPatientId, targetSessionId);
        if (await failedFile.exists()) {
          await failedFile.delete();
          print("[SESSION] Cleaned up failed session CSV file: ${failedFile.path}");
        }
        csvController.clear();
      } catch (cleanupError) {
        print("[SESSION] Cleanup error: $cleanupError");
      }
    }
  }

  Future<void> stopSession() async {
    if (state != DataCollectionState.collecting) return;
    
    state = DataCollectionState.stopping;
    endTime = DateTime.now();
    actualDuration = endTime!.difference(startTime!);
    
    _syncTimer?.cancel();
    _sessionTimer?.cancel();

    final bleService = ref.read(wearableServiceProvider);

    try {
      // Send command 0x02 to the hardware
      await bleService.writeCommand(BleCommands.stopCollection);
      
      state = DataCollectionState.finalSync;
      // Wait a short moment to let the hardware stop and settle
      await Future.delayed(const Duration(seconds: 1));

      // Perform final synchronization
      final synced = await synchronizeData(isFinalSync: true);
      if (!synced) {
        state = DataCollectionState.error;
        return;
      }
      state = DataCollectionState.completed;
      
      // Save to past collections
      // Wait for backend to be updated then refresh the list
      await Future.delayed(const Duration(milliseconds: 500));
      ref.read(pastCollectionsProvider.notifier).refresh();

      // Clear in-memory CSV state after session termination
      ref.read(csvControllerProvider.notifier).clear();
    } catch (e) {
      state = DataCollectionState.error;
      print("Failed to stop session: $e");
    }
  }

  Future<bool> synchronizeData({bool silent = false, bool isFinalSync = false}) async {
    if (currentPatient == null || sessionId == null) {
      print("[SYNC] synchronizeData() aborted: patient=${currentPatient?.id}, session=$sessionId");
      return false;
    }

    // Lock verification to prevent overlapping sync operations
    while (_isSyncing) {
      await _syncCompleter?.future;
    }

    _isSyncing = true;
    _syncCompleter = Completer<void>();

    final bleService = ref.read(wearableServiceProvider);
    final csvController = ref.read(csvControllerProvider.notifier);

    final completer = Completer<String>();
    final buffer = StringBuffer();
    Timer? timeoutTimer;
    StreamSubscription<String>? sub;
    int chunkCount = 0;

    void finishSync(String reason) {
      if (!completer.isCompleted) {
        timeoutTimer?.cancel();
        sub?.cancel();
        
        // Strip the END_SYNC sentinel and trailing content before completing
        String data = buffer.toString();
        if (data.contains('END_SYNC')) {
          final sentinelIndex = data.indexOf('END_SYNC');
          data = data.substring(0, sentinelIndex);
        }
        print("[SYNC] Completing sync ($reason). Chunks received: $chunkCount, data length: ${data.length}");
        completer.complete(data);
      }
    }

    void resetTimeout() {
      timeoutTimer?.cancel();
      timeoutTimer = Timer(const Duration(milliseconds: 1500), () {
        finishSync('inactivity timeout 1.5s');
      });
    }

    try {
      print("[SYNC] Starting synchronizeData() for patient=${currentPatient!.id}, session=$sessionId");

      // Setup listener on csvDataStream to accumulate chunked BLE data
      sub = bleService.csvDataStream.listen((chunk) {
        chunkCount++;
        print("[SYNC] 📦 Chunk #$chunkCount received (${chunk.length} chars)");
        
        buffer.write(chunk);

        // Check accumulated buffer for END_SYNC sentinel (handles split sentinels across notifications)
        if (buffer.toString().contains('END_SYNC')) {
          finishSync('END_SYNC sentinel received');
          return;
        }

        resetTimeout();
      });

      // Start initial timeout timer (5 seconds to give wearable time to process)
      timeoutTimer = Timer(const Duration(seconds: 5), () {
        finishSync('initial timeout 5s - no data received');
      });

      // 1. Send the 0x03 (Sync Data) command to the hardware.
      print("[SYNC] Sending SYNC_DATA command (0x03)...");
      await bleService.writeCommand(BleCommands.syncData);
      print("[SYNC] SYNC_DATA command sent, waiting for data...");

      // 2. Read only the new data (accumulate it from stream)
      final rawCsvData = await completer.future;

      print("[SYNC] Raw CSV data received: ${rawCsvData.length} chars, ${rawCsvData.isEmpty ? 'EMPTY' : '${rawCsvData.split('\n').length} lines'}");
      if (rawCsvData.isNotEmpty) {
        print("[SYNC] Readings received and stored locally.");
      }

      // 3. Append the new data to the existing CSV file, and
      // 4. Verify that the append operation completed successfully.
      final writeSucceeded = await csvController.appendAndVerifyData(
        currentPatient!.id,
        sessionId!,
        rawCsvData,
      );

      if (writeSucceeded) {
        lastSyncTime = DateTime.now();
        print("[SYNC] ✅ Sync completed successfully locally.");
        
        if (isFinalSync && !bleService.isMock) {
          print("[SYNC] Final sync requested. Uploading to cloud for patient ${currentPatient?.id}...");
          final dataService = ref.read(dataServiceProvider);
          final file = await csvController.getSessionFile(currentPatient!.id, sessionId!);
          final uploadSuccess = await file.exists() && await dataService.uploadData(
            await file.readAsString(),
            patientId: currentPatient?.id,
            collectionDate: startTime,
            sessionId: sessionId,
          );
          
          if (uploadSuccess) {
             print("[SYNC] ☁️ Cloud sync completed successfully for patient ${currentPatient?.id}.");
             if (currentPatient?.id != null) {
               ref.invalidate(patientPastCollectionsProvider(currentPatient!.id));
             }
          } else {
             print("[SYNC] Cloud sync failed; local CSV remains available for retry.");
             return false;
          }
        } else {
          print("[SYNC] Periodic sync - skipping cloud upload until session stops.");
        }

        return true;
      } else {
        print("[SYNC] ⚠️ Sync completed but no new data was received from wearable.");
        return false;
      }
    } catch (e) {
      print("[SYNC] ❌ Sync error: $e");
      rethrow;
    } finally {
      timeoutTimer?.cancel();
      await sub?.cancel();
      _isSyncing = false;
      if (!(_syncCompleter?.isCompleted ?? true)) {
        _syncCompleter?.complete();
      }
    }
  }
}

final sessionManagerProvider = NotifierProvider<SessionManager, DataCollectionState>(() => SessionManager());
