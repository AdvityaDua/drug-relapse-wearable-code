import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'tcp_service.dart';
import 'ble_service.dart';
import 'wearable_communication_service.dart';
import 'chatbot_service.dart';
import 'data_service.dart';
export 'data_service.dart';
export 'session_manager.dart';
import 'csv_controller.dart';
import '../models/patient.dart';
import '../models/wearable_device.dart';
import '../constants/environment.dart';

enum ConnectionMethod { wifi, bluetooth }

class ConnectionMethodNotifier extends Notifier<ConnectionMethod> {
  @override
  ConnectionMethod build() => ConnectionMethod.bluetooth; // Default to Bluetooth

  void setMethod(ConnectionMethod method) {
    state = method;
  }
}

final connectionMethodProvider = NotifierProvider<ConnectionMethodNotifier, ConnectionMethod>(() => ConnectionMethodNotifier());

// Providers for the underlying services
final _tcpServiceProvider = Provider<TcpService>((ref) => TcpService());
final _bleServiceProvider = Provider<BleService>((ref) => BleService());

// Abstract Provider (Replaces the old bleServiceProvider)
final wearableServiceProvider = Provider<WearableCommunicationService>((ref) {
  final method = ref.watch(connectionMethodProvider);
  if (method == ConnectionMethod.wifi) {
    return ref.watch(_tcpServiceProvider);
  } else {
    return ref.watch(_bleServiceProvider);
  }
});

// Alias bleServiceProvider to wearableServiceProvider for backwards compatibility
// In a full refactor, all callers of bleServiceProvider should use wearableServiceProvider.
final bleServiceProvider = Provider<WearableCommunicationService>((ref) {
  return ref.watch(wearableServiceProvider);
});

// Chatbot Service Provider
final chatbotServiceProvider = Provider<ChatbotService>((ref) {
  return ChatbotService();
});

// CSV Controller Provider
final csvControllerProvider = NotifierProvider<CsvController, List<List<dynamic>>>(() {
  return CsvController();
});

// SessionManager is now a Notifier and defines its own provider in session_manager.dart

// Patient Provider State (Current Selected Patient)
class PatientNotifier extends Notifier<Patient?> {
  @override
  Patient? build() => null;

  void setPatient(Patient? patient) {
    state = patient;
  }

  void clearPatient() {
    state = null;
  }
}

final patientProvider = NotifierProvider<PatientNotifier, Patient?>(() => PatientNotifier());

// Patients List State (All Patients)
class PatientsListNotifier extends AsyncNotifier<List<Patient>> {
  @override
  Future<List<Patient>> build() async {
    return fetchPatients();
  }

  Future<List<Patient>> fetchPatients() async {
    final dataService = ref.read(dataServiceProvider);
    try {
      final patients = await dataService.getPatients();
      return patients;
    } catch (e) {
      if (Environment.useMockMode) {
        return [
          Patient(id: 'P001', name: 'Rahul Mehta'),
          Patient(id: 'P002', name: 'Priya Sharma'),
          Patient(id: 'P003', name: 'Amit Verma'),
          Patient(id: 'P004', name: 'Sneha Patel'),
        ];
      }
      rethrow;
    }
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => fetchPatients());
  }

  Future<bool> removePatient(String id) async {
    final dataService = ref.read(dataServiceProvider);
    try {
      bool success = false;
      if (Environment.useMockMode) {
        await Future.delayed(const Duration(milliseconds: 300));
        success = true;
      } else {
        success = await dataService.deletePatient(id);
      }

      if (success) {
        if (Environment.useMockMode) {
          final currentList = state.value ?? [];
          state = AsyncValue.data(currentList.where((p) => p.id != id).toList());
        } else {
          await refresh();
        }
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  Future<Patient> createPatient({
    required String name,
    String? dateOfBirth,
    String? gender,
    String? deviceId,
    String? substanceType,
    String? diagnosisNotes,
    String? notes,
  }) async {
    final dataService = ref.read(dataServiceProvider);
    Patient newPatient;
    if (Environment.useMockMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      final nextId = 'P00${(state.value?.length ?? 0) + 1}';
      newPatient = Patient(
        id: nextId,
        name: name,
        dateOfBirth: dateOfBirth,
        gender: gender,
        deviceId: deviceId,
        substanceType: substanceType,
        diagnosisNotes: diagnosisNotes,
        notes: notes,
      );
      addPatient(newPatient);
    } else {
      newPatient = await dataService.createPatient(
        name: name,
        dateOfBirth: dateOfBirth,
        gender: gender,
        deviceId: deviceId,
        substanceType: substanceType,
        diagnosisNotes: diagnosisNotes,
        notes: notes,
      );
      await refresh();
    }
    return newPatient;
  }

  void addPatient(Patient patient) {
    final currentList = state.value ?? [];
    state = AsyncValue.data([...currentList, patient]);
  }
}

final patientsListProvider = AsyncNotifierProvider<PatientsListNotifier, List<Patient>>(() => PatientsListNotifier());

// Patient Collection Days State (Map of patientId -> dayNumber)
class PatientDaysNotifier extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => {};

  void setDayForPatient(String patientId, int day) {
    state = {...state, patientId: day};
  }
}

final patientDaysProvider = NotifierProvider<PatientDaysNotifier, Map<String, int>>(() => PatientDaysNotifier());

// Mock Mode State
class MockModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() {
    state = !state;
  }
  
  void setMode(bool isMock) {
    state = isMock;
  }
}

final mockModeProvider = NotifierProvider<MockModeNotifier, bool>(() => MockModeNotifier());

// Streams from WearableService
final isScanningProvider = StreamProvider<bool>((ref) {
  return ref.watch(wearableServiceProvider).isScanning;
});

// Connection state provider
final connectionStateProvider = StreamProvider<bool>((ref) {
  return ref.watch(wearableServiceProvider).connectionStateStream;
});

// Scanned devices list
final scannedDevicesProvider = StreamProvider<List<WearableDevice>>((ref) {
  return ref.watch(wearableServiceProvider).scannedDevices;
});

// Battery – uses keepAlive so the last emitted value persists across rebuilds
final batteryProvider = StreamProvider<int>((ref) {
  ref.keepAlive();
  return ref.watch(wearableServiceProvider).batteryStream;
});

final liveDataProvider = StreamProvider<String>((ref) {
  return ref.watch(wearableServiceProvider).liveDataStream;
});


