import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/patient.dart';
import '../models/wearable_device.dart';
import 'providers.dart';
import 'session_manager.dart';

class DeviceAssignmentState {
  const DeviceAssignmentState({this.deviceId, this.message, this.isConnecting = false, this.isError = false});
  final String? deviceId;
  final String? message;
  final bool isConnecting;
  final bool isError;
}

class DeviceAssignmentNotifier extends Notifier<DeviceAssignmentState> {
  @override
  DeviceAssignmentState build() => const DeviceAssignmentState();

  Future<void> connect(WearableDevice device, Patient patient) async {
    if (state.isConnecting) return;
    final wearable = ref.read(wearableServiceProvider);
    final data = ref.read(dataServiceProvider);
    state = DeviceAssignmentState(deviceId: device.id, isConnecting: true, message: 'Connecting to ${device.name} for ${patient.name}…');
    try {
      if (!await wearable.connect(device.id)) {
        state = DeviceAssignmentState(isError: true, message: 'Could not connect to ${device.name}. Please try again.');
        return;
      }
      Patient updated;
      try {
        updated = await data.updatePatientDevice(patient.id, device.id);
      } catch (_) {
        await wearable.disconnect();
        state = const DeviceAssignmentState(isError: true, message: 'Connected to the device, but could not assign it to the patient. Please try again.');
        return;
      }
      // Never replace a different patient selected while the connection was pending.
      if (ref.read(patientProvider)?.id == patient.id) {
        ref.read(patientProvider.notifier).setPatient(updated);
        ref.read(sessionManagerProvider.notifier).setPatient(updated);
      }
      await ref.read(patientsListProvider.notifier).refresh();
      state = DeviceAssignmentState(deviceId: device.id, message: '${device.name} connected for ${patient.name}.');
    } catch (_) {
      state = DeviceAssignmentState(isError: true, message: 'Could not connect to ${device.name}. Please try again.');
    }
  }

  void clear() => state = const DeviceAssignmentState();
}

final deviceAssignmentProvider = NotifierProvider<DeviceAssignmentNotifier, DeviceAssignmentState>(DeviceAssignmentNotifier.new);
