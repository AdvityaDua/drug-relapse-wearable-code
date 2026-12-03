import 'dart:async';
import '../models/wearable_device.dart';

abstract class WearableCommunicationService {
  bool isMock = false;

  /// Starts scanning for devices (or simulates scanning for Wi-Fi AP)
  Future<void> startScan();

  /// Stops scanning
  Future<void> stopScan();

  /// Connects to a specific device by ID
  Future<bool> connect(String deviceId);

  /// Disconnects from the current device
  Future<void> disconnect();

  /// Writes raw string to the device
  Future<void> writeString(String text);

  /// Writes a specific command to the device
  Future<void> writeCommand(int command, [List<int>? payload]);

  /// Reads the device status. Returns a map like {'isCollecting': bool, 'patientId': String} or null if not supported.
  Future<Map<String, dynamic>?> readStatus();

  /// Explicitly requests a battery reading from the device
  Future<void> readBattery();

  /// Getters and Streams
  bool get isConnected;
  int? get batteryLevel;

  Stream<bool> get connectionStateStream;
  Stream<List<WearableDevice>> get scannedDevices;
  Stream<bool> get isScanning;
  Stream<int> get batteryStream;
  Stream<String> get liveDataStream;
  Stream<String> get csvDataStream;
}
