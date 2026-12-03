import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:health_wearable/features/patient/assign_device_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:health_wearable/core/models/patient.dart';
import 'package:health_wearable/core/models/wearable_device.dart';
import 'package:health_wearable/core/services/data_service.dart';
import 'package:health_wearable/core/services/device_assignment.dart';
import 'package:health_wearable/core/services/providers.dart';
import 'package:health_wearable/core/services/wearable_communication_service.dart';

class DelayedWearable extends WearableCommunicationService {
  final result = Completer<bool>();
  bool disconnected = false;
  @override
  bool get isConnected => true;
  @override
  Stream<bool> get connectionStateStream => Stream.value(true);
  @override
  Stream<int> get batteryStream => Stream.value(31);
  @override
  Stream<bool> get isScanning => Stream.value(false);
  @override
  Stream<List<WearableDevice>> get scannedDevices => Stream.value([]);
  @override
  Future<void> startScan() async {}
  @override
  Future<bool> connect(String deviceId) => result.future;
  @override
  Future<void> disconnect() async { disconnected = true; }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
class AssignmentData extends DataService {
  AssignmentData({this.fail = false}) : super(MockClient((_) async => http.Response('', 500)));
  final bool fail;
  String? assignedPatient;
  @override
  Future<Patient> updatePatientDevice(String id, String deviceId) async {
    assignedPatient = id;
    if (fail) throw Exception('Failed');
    return Patient(id: id, name: 'Patient A', deviceId: deviceId);
  }
  @override
  Future<List<Patient>> getPatients() async => [];
}

void main() {
  testWidgets('connected card fits a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(overrides: [
      wearableServiceProvider.overrideWithValue(DelayedWearable()),
      dataServiceProvider.overrideWithValue(AssignmentData()),
    ]);
    addTearDown(container.dispose);
    container.read(patientProvider.notifier).setPatient(Patient(id: '1', name: 'Patient A'));
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MaterialApp(home: AssignDeviceScreen())));
    await tester.pumpAndSettle();
    expect(find.text('NUDGE BAND'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('finishes assignment after navigation and preserves a newly selected patient', () async {
    final wearable = DelayedWearable();
    final data = AssignmentData();
    final container = ProviderContainer(overrides: [
      wearableServiceProvider.overrideWithValue(wearable),
      dataServiceProvider.overrideWithValue(data),
    ]);
    addTearDown(container.dispose);
    final first = Patient(id: '1', name: 'Patient A');
    container.read(patientProvider.notifier).setPatient(first);
    final task = container.read(deviceAssignmentProvider.notifier).connect(WearableDevice(id: 'band', name: 'Nudge Band', rssi: -50), first);
    expect(container.read(deviceAssignmentProvider).isConnecting, isTrue);
    container.read(patientProvider.notifier).setPatient(Patient(id: '2', name: 'Patient B'));
    wearable.result.complete(true);
    await task;
    expect(data.assignedPatient, '1');
    expect(container.read(patientProvider)?.id, '2');
    expect(container.read(deviceAssignmentProvider).message, contains('connected'));
  });
  test('disconnects and reports assignment failure', () async {
    final wearable = DelayedWearable();
    final container = ProviderContainer(overrides: [
      wearableServiceProvider.overrideWithValue(wearable),
      dataServiceProvider.overrideWithValue(AssignmentData(fail: true)),
    ]);
    addTearDown(container.dispose);
    final task = container.read(deviceAssignmentProvider.notifier).connect(WearableDevice(id: 'band', name: 'Band', rssi: -50), Patient(id: '1', name: 'Patient A'));
    wearable.result.complete(true);
    await task;
    expect(wearable.disconnected, isTrue);
    expect(container.read(deviceAssignmentProvider).isError, isTrue);
  });
}
