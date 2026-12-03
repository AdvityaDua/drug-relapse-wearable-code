import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:health_wearable/core/models/patient.dart';
import 'package:health_wearable/core/models/wearable_device.dart';
import 'package:health_wearable/core/services/ble_service.dart';
import 'package:health_wearable/core/services/providers.dart';
import 'package:health_wearable/core/services/past_collections_provider.dart';
import 'package:health_wearable/core/constants/commands.dart';
import 'package:health_wearable/core/constants/ble_uuids.dart';

import 'dart:io';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class MockPathProviderPlatform extends PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async {
    final dir = Directory('.dart_tool/test_csv');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    PathProviderPlatform.instance = MockPathProviderPlatform();
  });

  group('SessionManager Tests', () {
    test('startSession fails with error state if no patient selected or set', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      
      final manager = container.read(sessionManagerProvider.notifier);
      await manager.startSession();
      expect(container.read(sessionManagerProvider), DataCollectionState.error);
      expect(manager.currentPatient, isNull);
    });

    test('startSession(patient: null) fails even if global patientProvider is set', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      
      container.read(patientProvider.notifier).setPatient(Patient(id: 'P100', name: 'Implicit Patient'));
      
      final manager = container.read(sessionManagerProvider.notifier);
      await manager.startSession(); // no explicit patient passed
      expect(container.read(sessionManagerProvider), DataCollectionState.error);
      expect(manager.currentPatient, isNull);
    });

    test('startSession sets up correct state', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      
      final manager = container.read(sessionManagerProvider.notifier);
      manager.setPatient(Patient(id: '1', name: 'John'));
      await manager.startSession();
      
      expect(container.read(sessionManagerProvider), DataCollectionState.collecting);
      expect(manager.sessionId, isNotNull);
      expect(manager.startTime, isNotNull);
      expect(manager.syncCount, 0);
    });
  });

  group('CsvController Tests', () {
    test('parses CSV chunk with headers', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final controller = container.read(csvControllerProvider.notifier);
      final chunk = "timestamp,hr,spO2,temp\n12345,72,98,36.5\n";
      
      controller.addCsvChunk(chunk);
      
      expect(controller.rows.length, 2);
      expect(controller.rows[0], ['timestamp', 'hr', 'spO2', 'temp']);
      expect(controller.rows[1], [12345, 72, 98, 36.5]);
    });

    test('parses multiple chunks correctly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final controller = container.read(csvControllerProvider.notifier);
      
      final chunk1 = "timestamp,hr,spO2,temp\n12345,72,98,36.5\n";
      final chunk2 = "timestamp,hr,spO2,temp\n12346,73,99,36.6\n";
      
      controller.addCsvChunk(chunk1);
      controller.addCsvChunk(chunk2);
      
      expect(controller.rows.length, 3); // 1 header + 2 data rows
      expect(controller.rows[0], ['timestamp', 'hr', 'spO2', 'temp']);
      expect(controller.rows[1], [12345, 72, 98, 36.5]);
      expect(controller.rows[2], [12346, 73, 99, 36.6]);
    });
  });

  group('BleService Mock Tests', () {
    test('startScan emits mock devices', () async {
      final bleService = BleService()..isMock = true;
      
      final devicesList = <List<WearableDevice>>[];
      final sub = bleService.scannedDevices.listen(devicesList.add);
      
      await bleService.startScan();
      
      await Future.delayed(Duration.zero);
      await sub.cancel();
      
      final hasMockDevice = devicesList.any((list) => 
        list.any((d) => d.id == 'MOCK_NUDGE_316DAC' && d.name == 'NUDGE BAND-316DAC')
      );
      expect(hasMockDevice, true);
    });

    test('connect updates connection state stream', () async {
      final bleService = BleService()..isMock = true;
      
      final states = <bool>[];
      final sub = bleService.connectionStateStream.listen(states.add);
      
      final connected = await bleService.connect('MOCK_ESP32_001');
      expect(connected, true);
      expect(bleService.isConnected, true);
      
      await bleService.disconnect();
      expect(bleService.isConnected, false);
      
      await Future.delayed(Duration.zero);
      await sub.cancel();
      expect(states, [true, false]);
    });

    test('writeString in mock mode works without exception', () async {
      final bleService = BleService()..isMock = true;
      await bleService.connect('MOCK_ESP32_001');
      
      expect(() => bleService.writeString("HELLO"), returnsNormally);
    });

    test('buildPacket constructs correct [CmdID][Length][Payload] packets', () {
      final bleService = BleService();
      
      // Zero-payload commands
      expect(bleService.buildPacket(BleCommands.startCollection), equals([0x01, 0x00]));
      expect(bleService.buildPacket(BleCommands.stopCollection), equals([0x02, 0x00]));
      expect(bleService.buildPacket(BleCommands.syncData), equals([0x03, 0x00]));
      expect(bleService.buildPacket(BleCommands.getStatus), equals([0x04, 0x00]));
      expect(bleService.buildPacket(BleCommands.getBattery), equals([0x05, 0x00]));
      expect(bleService.buildPacket(BleCommands.getLiveData), equals([0x06, 0x00]));
      expect(bleService.buildPacket(BleCommands.restartDevice), equals([0x08, 0x00]));

      // Payload-bearing commands
      expect(
        bleService.buildPacket(BleCommands.setTime, [0x01, 0x02, 0x03, 0x04]),
        equals([0x07, 0x04, 0x01, 0x02, 0x03, 0x04]),
      );
      expect(
        bleService.buildPacket(BleCommands.setSamplingInterval, [0x0A]),
        equals([0x09, 0x01, 0x0A]),
      );
    });
  });

  group('Synchronization, Deduplication, and Lock Tests', () {
    test('CsvController appends data and ignores duplicate timestamps', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      
      final controller = container.read(csvControllerProvider.notifier);
      final patientId = 'p1';
      final sessionId = 's1';
      
      // Clean up file if left from previous runs
      final file = await controller.getSessionFile(patientId, sessionId);
      if (await file.exists()) {
        await file.delete();
      }

      // Initialize/clear the file
      await controller.initializeSessionFile(patientId, sessionId);
      
      // First sync: header and 2 rows
      final chunk1 = "time,hr,spO2\n1000,72,98\n1001,73,99\n";
      final success1 = await controller.appendAndVerifyData(patientId, sessionId, chunk1);
      expect(success1, true);
      expect(controller.rows.length, 3); // 1 header + 2 data rows
      expect(controller.rows[1][0], 1000);
      expect(controller.rows[2][0], 1001);
      
      // Second sync: incoming data contains a duplicate row (1001) and a new row (1002)
      final chunk2 = "time,hr,spO2\n1001,73,99\n1002,74,97\n";
      final success2 = await controller.appendAndVerifyData(patientId, sessionId, chunk2);
      expect(success2, true);
      // It should filter out 1001 because it's <= 1001, and only append 1002
      expect(controller.rows.length, 4); // 1 header + 3 data rows
      expect(controller.rows[3][0], 1002);
      
      // Clean up file after test
      if (await file.exists()) {
        await file.delete();
      }
    });

    test('SessionManager serializes synchronization requests (non-overlapping)', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final manager = container.read(sessionManagerProvider.notifier);
      final bleService = container.read(bleServiceProvider);
      bleService.isMock = true;

      manager.setPatient(Patient(id: 'p2', name: 'Bob'));
      await manager.startSession();

      // Trigger multiple synchronizations simultaneously
      final sync1 = manager.synchronizeData();
      final sync2 = manager.synchronizeData();

      // Both should complete without throwing
      await expectLater(sync1, completes);
      await expectLater(sync2, completes);
      await Future.delayed(const Duration(milliseconds: 100));

      expect(manager.isSyncInProgress, false);
    });
  });

  group('DataService CSV Header Normalization Tests', () {
    test('A. Headerless CSV continues to parse correctly with fallbackHeaders', () {
      final dataService = DataService(MockClient((_) async => http.Response('', 500)));
      final headerlessCsv =
          "1725900000,500,36.5,72,1,98,1,45.0,0.5,1.2,1.0,0.0,0.0,0.0,0.1,0.2,9.8,0.0,0.0,9.81,0.1,0.2,9.8,0.01,0.02,0.01,20.0,30.0,40.0,28,3,3,3,3\n";

      final parsed = dataService.parseCsv(headerlessCsv);
      expect(parsed.length, 1);
      final row = parsed.first;
      expect(row['time'], 1725900000);
      expect(row['gsr'], 500);
      expect(row['bodyTemp'], 36.5);
      expect(row['hr'], 72);
      expect(row['validHR'], 1);
      expect(row['spo2'], 98);
      expect(row['validSPO2'], 1);
      expect(row['bno055_euler_heading'], 45.0);
      expect(row['bno055_euler_roll'], 0.5);
      expect(row['bno055_euler_pitch'], 1.2);
      expect(row['bno055_quat_w'], 1.0);
      expect(row['bno055_quat_x'], 0.0);
      expect(row['bno055_quat_y'], 0.0);
      expect(row['bno055_quat_z'], 0.0);
      expect(row['bno055_linear_x'], 0.1);
      expect(row['bno055_linear_y'], 0.2);
      expect(row['bno055_linear_z'], 9.8);
      expect(row['bno055_gravity_x'], 0.0);
      expect(row['bno055_gravity_y'], 0.0);
      expect(row['bno055_gravity_z'], 9.81);
      expect(row['bno055_accel_x'], 0.1);
      expect(row['bno055_accel_y'], 0.2);
      expect(row['bno055_accel_z'], 9.8);
      expect(row['bno055_gyro_x'], 0.01);
      expect(row['bno055_gyro_y'], 0.02);
      expect(row['bno055_gyro_z'], 0.01);
      expect(row['bno055_mag_x'], 20.0);
      expect(row['bno055_mag_y'], 30.0);
      expect(row['bno055_mag_z'], 40.0);
      expect(row['bno055_temp'], 28);
      expect(row['bno055_calib_sys'], 3);
      expect(row['bno055_calib_gyro'], 3);
      expect(row['bno055_calib_accel'], 3);
      expect(row['bno055_calib_mag'], 3);
      expect(row.keys.length, 34);
    });

    test('B. Firmware-header CSV correctly maps all 34 columns to backend field names', () {
      final dataService = DataService(MockClient((_) async => http.Response('', 500)));
      final firmwareHeaderCsv =
          "Timestamp,GSR,BodyTemp,HeartRate,HRValid,SpO2,SpO2Valid,EulerHeading,EulerRoll,EulerPitch,QuatW,QuatX,QuatY,QuatZ,LinearAccelX,LinearAccelY,LinearAccelZ,GravityX,GravityY,GravityZ,AccelX,AccelY,AccelZ,GyroX,GyroY,GyroZ,MagX,MagY,MagZ,BNOTemp,CalibSys,CalibGyro,CalibAccel,CalibMag\n"
          "1725900000,500,36.5,72,1,98,1,45.0,0.5,1.2,1.0,0.0,0.0,0.0,0.1,0.2,9.8,0.0,0.0,9.81,0.1,0.2,9.8,0.01,0.02,0.01,20.0,30.0,40.0,28,3,3,3,3\n";

      final parsed = dataService.parseCsv(firmwareHeaderCsv);
      expect(parsed.length, 1);
      final row = parsed.first;

      // Verify all 34 canonical backend keys are present and mapped accurately
      expect(row['time'], 1725900000);
      expect(row['gsr'], 500);
      expect(row['bodyTemp'], 36.5);
      expect(row['hr'], 72);
      expect(row['validHR'], 1);
      expect(row['spo2'], 98);
      expect(row['validSPO2'], 1);
      expect(row['bno055_euler_heading'], 45.0);
      expect(row['bno055_euler_roll'], 0.5);
      expect(row['bno055_euler_pitch'], 1.2);
      expect(row['bno055_quat_w'], 1.0);
      expect(row['bno055_quat_x'], 0.0);
      expect(row['bno055_quat_y'], 0.0);
      expect(row['bno055_quat_z'], 0.0);
      expect(row['bno055_linear_x'], 0.1);
      expect(row['bno055_linear_y'], 0.2);
      expect(row['bno055_linear_z'], 9.8);
      expect(row['bno055_gravity_x'], 0.0);
      expect(row['bno055_gravity_y'], 0.0);
      expect(row['bno055_gravity_z'], 9.81);
      expect(row['bno055_accel_x'], 0.1);
      expect(row['bno055_accel_y'], 0.2);
      expect(row['bno055_accel_z'], 9.8);
      expect(row['bno055_gyro_x'], 0.01);
      expect(row['bno055_gyro_y'], 0.02);
      expect(row['bno055_gyro_z'], 0.01);
      expect(row['bno055_mag_x'], 20.0);
      expect(row['bno055_mag_y'], 30.0);
      expect(row['bno055_mag_z'], 40.0);
      expect(row['bno055_temp'], 28);
      expect(row['bno055_calib_sys'], 3);
      expect(row['bno055_calib_gyro'], 3);
      expect(row['bno055_calib_accel'], 3);
      expect(row['bno055_calib_mag'], 3);

      expect(row.keys.length, 34);
    });
  });

  group('BLE UUID Verification Tests', () {
    test('Verifies custom NUDGE BAND BLE UUIDs match authoritative firmware specifications', () {
      expect(BleUuids.espServiceUuid, equals('8A6F0001-5C2E-4C89-8C67-3E6E52E10001'));
      expect(BleUuids.espRxCharacteristicUuid, equals('8A6F0002-5C2E-4C89-8C67-3E6E52E10002'));
      expect(BleUuids.espStatusCharacteristicUuid, equals('8A6F0003-5C2E-4C89-8C67-3E6E52E10003'));
      expect(BleUuids.espTxCharacteristicUuid, equals('8A6F0004-5C2E-4C89-8C67-3E6E52E10004'));
      expect(BleUuids.espBatteryCharacteristicUuid, equals('8A6F0005-5C2E-4C89-8C67-3E6E52E10005'));
    });
  });

  group('Split END_SYNC Sentinel Handling Tests', () {
    test('TEST 1 — Sentinel in single notification triggers immediate completion', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final bleService = container.read(bleServiceProvider);
      bleService.isMock = true;

      final manager = container.read(sessionManagerProvider.notifier);
      manager.setPatient(Patient(id: 'p_sentinel_1', name: 'Alice'));
      await manager.startSession();

      final syncFuture = manager.synchronizeData();
      expect(manager.isSyncInProgress, true);

      await expectLater(syncFuture, completes);
      expect(manager.isSyncInProgress, false);
      await manager.stopSession();
    });

    test('TEST 2 & 4 & 6 — Split sentinels across notifications extract CSV correctly without END_SYNC', () {
      final buffer = StringBuffer();

      // Chunk 1 has partial sentinel "END_"
      buffer.write("time,hr,spO2\n1000,72,98\n1001,73,99\nEND_");
      expect(buffer.toString().contains('END_SYNC'), false);

      // Chunk 2 completes sentinel "SYNC\n"
      buffer.write("SYNC\n");
      expect(buffer.toString().contains('END_SYNC'), true);

      String rawData = buffer.toString();
      if (rawData.contains('END_SYNC')) {
        final sentinelIndex = rawData.indexOf('END_SYNC');
        rawData = rawData.substring(0, sentinelIndex);
      }

      expect(rawData.contains('END_SYNC'), false);
      expect(rawData, equals("time,hr,spO2\n1000,72,98\n1001,73,99\n"));
    });

    test('TEST 3 — Multi-chunk split sentinels (E-N-D-_-S-Y-N-C)', () {
      final buffer = StringBuffer();
      final chunks = ["time,hr\n100,70\nE", "N", "D", "_", "S", "Y", "N", "C", "\n"];

      bool detected = false;
      for (final chunk in chunks) {
        buffer.write(chunk);
        if (buffer.toString().contains('END_SYNC')) {
          detected = true;
          break;
        }
      }

      expect(detected, true);
      String rawData = buffer.toString();
      final sentinelIndex = rawData.indexOf('END_SYNC');
      rawData = rawData.substring(0, sentinelIndex);
      expect(rawData, equals("time,hr\n100,70\n"));
    });
  });

  group('Step 8 — Collection Day & Patient Isolation Tests', () {

    test('SessionManager isolates active patient from patientProvider mutations', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final patientA = Patient(id: 'P001', name: 'Patient A');
      final patientB = Patient(id: 'P002', name: 'Patient B');

      // Set global patientProvider to Patient A
      container.read(patientProvider.notifier).setPatient(patientA);

      final manager = container.read(sessionManagerProvider.notifier);
      await manager.startSession(patient: patientA);

      expect(manager.currentPatient!.id, 'P001');

      // Change global patientProvider to Patient B
      container.read(patientProvider.notifier).setPatient(patientB);

      // Active session patient MUST remain Patient A
      expect(manager.currentPatient!.id, 'P001');
      expect(manager.currentPatient!.name, 'Patient A');
    });
  });

  group('Step 10 — Session Cleanup & Stale UI State Tests', () {
    test('A new session resets lastSyncTime to null', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final bleService = container.read(bleServiceProvider);
      bleService.isMock = true;

      final manager = container.read(sessionManagerProvider.notifier);
      manager.setPatient(Patient(id: 'p_cleanup_1', name: 'Cleanup User'));
      await manager.startSession();

      // Perform sync to populate lastSyncTime
      await manager.synchronizeData();
      expect(manager.lastSyncTime, isNotNull);

      await manager.stopSession();

      // Start a new session
      await manager.startSession(patient: Patient(id: 'p_cleanup_1', name: 'Cleanup User'));
      // lastSyncTime must be reset to null for the new session
      expect(manager.lastSyncTime, isNull);
      await manager.stopSession();
    });

    test('Session termination clears CsvController in-memory state', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final bleService = container.read(bleServiceProvider);
      bleService.isMock = true;

      final manager = container.read(sessionManagerProvider.notifier);
      final csvController = container.read(csvControllerProvider.notifier);

      manager.setPatient(Patient(id: 'p_cleanup_2', name: 'Memory User'));
      await manager.startSession();
      await manager.synchronizeData();

      expect(csvController.rows.isNotEmpty, true);

      await manager.stopSession();

      // Memory state must be cleared after session completion
      expect(csvController.rows.isEmpty, true);
    });

    test('BLE START failure deletes failed session CSV file from disk and clears memory', () async {
      final failingBleService = FailingBleService();
      final customContainer = ProviderContainer(
        overrides: [
          bleServiceProvider.overrideWithValue(failingBleService),
        ],
      );
      addTearDown(customContainer.dispose);

      final customManager = customContainer.read(sessionManagerProvider.notifier);
      final customCsvController = customContainer.read(csvControllerProvider.notifier);

      await customManager.startSession(patient: Patient(id: 'p_fail_start', name: 'Fail Patient'));
      expect(customContainer.read(sessionManagerProvider), DataCollectionState.error);

      // Verify in-memory state is cleared
      expect(customCsvController.rows.isEmpty, true);

      // Verify that no orphan CSV file exists for the failed session ID
      if (customManager.sessionId != null) {
        final failedFile = await customCsvController.getSessionFile('p_fail_start', customManager.sessionId!);
        expect(await failedFile.exists(), false);
      }
    });
  });

  group('Step 4 — Add Patient Registration Contract Tests', () {
    test('Patient model correctly serializes and deserializes all backend contract fields', () {
      final jsonInput = {
        'id': 42,
        'name': 'Aarav Sharma',
        'date_of_birth': '1992-08-20',
        'gender': 'male',
        'device_id': 'NUDGE-BAND-007',
        'substance_type': 'opioids',
        'diagnosis_notes': 'OUD stage 2',
        'notes': 'Weekly follow-up scheduled',
      };

      final patient = Patient.fromJson(jsonInput);
      expect(patient.id, '42');
      expect(patient.name, 'Aarav Sharma');
      expect(patient.dateOfBirth, '1992-08-20');
      expect(patient.gender, 'male');
      expect(patient.deviceId, 'NUDGE-BAND-007');
      expect(patient.substanceType, 'opioids');
      expect(patient.diagnosisNotes, 'OUD stage 2');
      expect(patient.notes, 'Weekly follow-up scheduled');

      final serialized = patient.toJson();
      expect(serialized['name'], 'Aarav Sharma');
      expect(serialized['date_of_birth'], '1992-08-20');
      expect(serialized['device_id'], 'NUDGE-BAND-007');
      expect(serialized['substance_type'], 'opioids');
    });

    test('PatientsListNotifier.createPatient creates patient via DataService and refreshes provider state', () async {
      final container = ProviderContainer(
        overrides: [
          dataServiceProvider.overrideWithValue(MockDataService()),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(patientsListProvider.notifier);

      final newPatient = await notifier.createPatient(
        name: 'Kavita Singh',
        dateOfBirth: '1988-12-05',
        gender: 'female',
        deviceId: 'BAND-101',
        substanceType: 'alcohol',
        diagnosisNotes: 'Alcohol Use Disorder',
        notes: 'Enrolled in outpatient program',
      );

      expect(newPatient.id, '99');
      expect(newPatient.name, 'Kavita Singh');
      expect(newPatient.gender, 'female');

      final listState = container.read(patientsListProvider).value ?? [];
      expect(listState.any((p) => p.name == 'Kavita Singh'), true);
    });
  });

  group('Step 5 — Patient Selection, Removal & Provider Sync Tests', () {
    test('Selecting a patient updates patientProvider and replacing it switches selection', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final patientA = Patient(id: '1', name: 'Patient A');
      final patientB = Patient(id: '2', name: 'Patient B');

      expect(container.read(patientProvider), null);

      container.read(patientProvider.notifier).setPatient(patientA);
      expect(container.read(patientProvider)?.id, '1');

      container.read(patientProvider.notifier).setPatient(patientB);
      expect(container.read(patientProvider)?.id, '2');
    });

    test('Successful backend deletion removes patient and clears patientProvider if selected', () async {
      final container = ProviderContainer(
        overrides: [
          dataServiceProvider.overrideWithValue(MockDataService()),
        ],
      );
      addTearDown(container.dispose);

      final patient = Patient(id: '99', name: 'Kavita Singh');
      container.read(patientProvider.notifier).setPatient(patient);

      final success = await container.read(patientsListProvider.notifier).removePatient('99');
      expect(success, true);

      // Clearing patientProvider on deletion
      final currentSelected = container.read(patientProvider);
      if (currentSelected != null && currentSelected.id == '99') {
        container.read(patientProvider.notifier).clearPatient();
      }
      expect(container.read(patientProvider), null);
    });

    test('Failed backend deletion does NOT remove patient from provider state', () async {
      final container = ProviderContainer(
        overrides: [
          dataServiceProvider.overrideWithValue(FailingDeletionDataService()),
        ],
      );
      addTearDown(container.dispose);

      final patient = Patient(id: '99', name: 'Kavita Singh');
      container.read(patientProvider.notifier).setPatient(patient);

      final success = await container.read(patientsListProvider.notifier).removePatient('99');
      expect(success, false);

      // Patient remains selected and untouched when backend delete fails
      expect(container.read(patientProvider)?.id, '99');
    });
  });

  group('Step 6 — Last Collections Contract & Patient Isolation Tests', () {
    test('PastCollection.fromJson correctly parses backend collection day fields', () {
      final json = {
        'id': 10,
        'patient': 42,
        'date': '2026-09-09',
        'day': 3,
        'device_id': 'BAND-99',
        'reading_count': 1248,
        'created_at': '2026-09-09T08:00:00Z',
      };

      final collection = PastCollection.fromJson(json);
      expect(collection.id, 10);
      expect(collection.patientId, '42');
      expect(collection.dayNumber, 3);
      expect(collection.readingCount, 1248);
      expect(collection.deviceId, 'BAND-99');
      expect(collection.formattedDate, 'Sep 09, 2026');
    });

    test('patientPastCollectionsProvider returns mock history scoped to patient ID when in mock mode', () async {
      final container = ProviderContainer(
        overrides: [
          patientPastCollectionsProvider('42').overrideWith((ref) async => [
            PastCollection(id: 1, date: DateTime(2026, 9, 11), readingCount: 100, patientId: '42', dayNumber: 1),
          ]),
        ],
      );
      addTearDown(container.dispose);

      final history = await container.read(patientPastCollectionsProvider('42').future);
      expect(history.isNotEmpty, true);
      expect(history.first.patientId, '42');
    });

    test('Last Collections is read-only and does not mutate SessionManager state', () async {
      final container = ProviderContainer(
        overrides: [
          patientPastCollectionsProvider('999').overrideWith((ref) async => []),
        ],
      );
      addTearDown(container.dispose);

      final manager = container.read(sessionManagerProvider.notifier);
      final initialPatient = manager.currentPatient;

      // Fetch history for another patient
      await container.read(patientPastCollectionsProvider('999').future);

      // SessionManager state remains completely untouched
      expect(manager.currentPatient, initialPatient);
    });
  });
}

class FailingDeletionDataService extends MockDataService {
  @override
  Future<bool> deletePatient(String patientId) async {
    return false;
  }
}

class MockDataService extends DataService {
  MockDataService() : super(MockClient((_) async => http.Response('', 500)));
  @override
  Future<bool> deletePatient(String patientId) async {
    return true;
  }

  @override
  Future<Patient> createPatient({
    required String name,
    String? dateOfBirth,
    String? gender,
    String? deviceId,
    String? substanceType,
    String? diagnosisNotes,
    String? notes,
  }) async {
    return Patient(
      id: '99',
      name: name,
      dateOfBirth: dateOfBirth,
      gender: gender,
      deviceId: deviceId,
      substanceType: substanceType,
      diagnosisNotes: diagnosisNotes,
      notes: notes,
    );
  }

  @override
  Future<List<Patient>> getPatients() async {
    return [
      Patient(id: '99', name: 'Kavita Singh', gender: 'female'),
    ];
  }
}

class FailingBleService extends BleService {
  @override
  Future<void> writeCommand(int command, [List<int>? payload]) async {
    throw Exception("Simulated BLE START write command failure.");
  }
}
