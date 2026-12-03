import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../constants/commands.dart';
import '../models/wearable_device.dart';
import '../constants/environment.dart';
import 'wearable_communication_service.dart';

class TcpService implements WearableCommunicationService {
  /// Set to [false] when you want to use the real ESP32 wearable via Wi-Fi.
  bool isMock = Environment.useMockMode;

  final String espHost = '192.168.4.1';
  final int espPort = 8080;

  // ── Connection state ──────────────────────────────────────────────────────
  final StreamController<bool> _connectionStateController = StreamController.broadcast();
  Stream<bool> get connectionStateStream => _connectionStateController.stream;

  bool _connected = false;
  bool get isConnected => _connected;

  // ── Scanned devices (Simulated for UI compatibility) ───────────────────────
  final StreamController<List<WearableDevice>> _devicesController = StreamController.broadcast();
  Stream<List<WearableDevice>> get scannedDevices => _devicesController.stream;

  final StreamController<bool> _isScanningController = StreamController.broadcast();
  Stream<bool> get isScanning => _isScanningController.stream;

  // ── Battery ───────────────────────────────────────────────────────────────
  final StreamController<int> _batteryController = StreamController.broadcast();
  Stream<int> get batteryStream => _batteryController.stream;

  int? _batteryLevel; 
  int? get batteryLevel => _batteryLevel;

  // ── Live sensor data (JSON) ────────────────────────────────────────────────
  final StreamController<String> _liveDataController = StreamController.broadcast();
  Stream<String> get liveDataStream => _liveDataController.stream;

  // ── CSV data chunks ───────────────────────────────────────────────────────
  final StreamController<String> _csvDataController = StreamController.broadcast();
  Stream<String> get csvDataStream => _csvDataController.stream;

  // ── Internal state ────────────────────────────────────────────────────────
  Socket? _socket;
  StreamSubscription? _socketSubscription;
  String _lineBuffer = '';

  // Mock Mode Timers
  Timer? _mockLiveDataTimer;

  // ─────────────────────────────────────────────────────────────────────────
  // SCANNING (Simulated)
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> startScan() async {
    // We simulate scanning just so the UI doesn't break, but in TCP mode
    // we don't actually scan. We just tell the UI "Hey, we are ready to connect to Nudge Band WiFi".
    _isScanningController.add(true);
    _devicesController.add([]); 
    await Future.delayed(const Duration(milliseconds: 500));

    // Expose a dummy device representing the Wi-Fi AP
    _devicesController.add([
      WearableDevice(
        id: espHost,
        name: 'Nudge Band WiFi',
        rssi: -50,
      ),
    ]);
    _isScanningController.add(false);
  }

  Future<void> stopScan() async {
    _isScanningController.add(false);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CONNECT / DISCONNECT
  // ─────────────────────────────────────────────────────────────────────────
  Future<bool> connect(String deviceId) async {
    if (isMock) {
      await Future.delayed(const Duration(seconds: 1));
      _connected = true;
      _connectionStateController.add(true);
      _batteryLevel = 82;
      _batteryController.add(_batteryLevel!);
      return true;
    } else {
      try {
        await disconnect(); // Ensure clean slate

        _socket = await Socket.connect(espHost, espPort, timeout: const Duration(seconds: 5));
        _connected = true;
        _connectionStateController.add(true);
        print("[TCP_SYNC] ✅ Connected to ESP32 at $espHost:$espPort");

        _socketSubscription = _socket!.listen(
          _handleIncomingData,
          onError: (error) {
            print("[TCP_SYNC] ❌ Socket Error: $error");
            disconnect();
          },
          onDone: () {
            print("[TCP_SYNC] ⚠️ Socket Closed by ESP32");
            disconnect();
          },
        );

        // Fetch initial battery on connect
        writeCommand(BleCommands.getBattery);
        return true;
      } catch (e) {
        print("[TCP_SYNC] ❌ Connection failed: $e");
        _connected = false;
        _connectionStateController.add(false);
        return false;
      }
    }
  }

  Future<void> disconnect() async {
    _connected = false;
    _connectionStateController.add(false);
    _batteryLevel = null;
    _mockLiveDataTimer?.cancel();
    _lineBuffer = '';

    await _socketSubscription?.cancel();
    _socketSubscription = null;
    
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DATA PARSING (Line Buffer)
  // ─────────────────────────────────────────────────────────────────────────
  void _handleIncomingData(List<int> data) {
    if (data.length == 1) {
      // The ESP32 might send battery updates as a single uint8_t byte
      // If we want to be safe, we check if it's not a printable character or if we specifically requested battery.
      // But based on the prompt: "Battery level updates are sent as a single uint8_t byte representing the percentage."
      // If data is exactly 1 byte, we'll assume it's the battery percentage.
      // Caution: If a JSON/CSV payload gets fragmented to exactly 1 byte, this could falsely trigger.
      // But assuming the prompt's protocol:
      final byte = data.first;
      if (byte <= 100) { 
        _batteryLevel = byte;
        _batteryController.add(_batteryLevel!);
        return;
      }
    }

    final chunk = utf8.decode(data, allowMalformed: true);
    _lineBuffer += chunk;

    // Process all complete lines separated by \n
    while (_lineBuffer.contains('\n')) {
      final newlineIndex = _lineBuffer.indexOf('\n');
      final line = _lineBuffer.substring(0, newlineIndex).trim();
      _lineBuffer = _lineBuffer.substring(newlineIndex + 1);

      if (line.isEmpty) continue;

      if (line.startsWith('{')) {
        // It's JSON live data
        _liveDataController.add(line);
      } else {
        // It's CSV data or END_SYNC sentinel
        // We append \n back so that the chunking simulation matches the old BLE behaviour
        _csvDataController.add(line + '\n');
      }
    }
    
    // Handle END_SYNC sentinel which might not have a newline
    if (_lineBuffer.contains('END_SYNC')) {
      _csvDataController.add('END_SYNC');
      _lineBuffer = _lineBuffer.replaceAll('END_SYNC', '');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // COMMANDS
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> writeString(String text) async {
    if (isMock) {
      if (text.trim() == "1") writeCommand(BleCommands.startCollection);
      else if (text.trim() == "2") writeCommand(BleCommands.stopCollection);
      else if (text.trim() == "3") writeCommand(BleCommands.syncData);
    } else {
      if (_socket != null) {
        try {
          _socket!.add(utf8.encode(text));
        } catch (e) {
          print("[TCP_SYNC] ❌ writeString failed: $e");
        }
      }
    }
  }

  Future<void> writeCommand(int command, [List<int>? payload]) async {
    if (isMock) {
      switch (command) {
        case BleCommands.startCollection:
          _mockLiveDataTimer?.cancel();
          _mockLiveDataTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
            writeCommand(BleCommands.getLiveData);
          });
          break;
        case BleCommands.stopCollection:
          _mockLiveDataTimer?.cancel();
          break;
        case BleCommands.syncData:
          await Future.delayed(const Duration(seconds: 1));
          final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          final header = 'time,gsr,bodyTemp,hr,validHR,spo2,validSPO2,lsm6dsox_accel_x,lsm6dsox_accel_y,lsm6dsox_accel_z,lsm6dsox_gyro_x,lsm6dsox_gyro_y,lsm6dsox_gyro_z,lsm6dsox_temp\\n';
          String row1 = '\$ts,500,36.5,72,1,98,1,0.1,0.2,9.8,0.01,0.02,0.01,28\\n';
          String row2 = '\${ts + 1},505,36.6,73,1,98,1,0.2,0.1,9.7,0.02,0.01,0.02,28\\n';
          String row3 = '\${ts + 2},495,36.4,71,1,97,1,0.0,0.3,9.9,0.01,0.02,0.00,28';
          _csvDataController.add(header + row1 + row2 + row3);
          break;
        case BleCommands.getLiveData:
          final rng = Random();
          _liveDataController.add(
            '{"time": \${DateTime.now().millisecondsSinceEpoch ~/ 1000}, "gsr": \${500 + rng.nextInt(20)}, "bodyTemp": 36.5, "hr": \${70 + rng.nextInt(10)}, "validHR": 1, "spo2": \${95 + rng.nextInt(5)}, "validSPO2": 1, "lsm6dsox_accel_x": 0.1, "lsm6dsox_accel_y": 0.2, "lsm6dsox_accel_z": 9.8, "lsm6dsox_gyro_x": 0.01, "lsm6dsox_gyro_y": 0.02, "lsm6dsox_gyro_z": 0.01, "lsm6dsox_temp": 28}'
          );
          break;
        case BleCommands.getBattery:
          if (_batteryLevel != null) {
            _batteryController.add(_batteryLevel!);
          }
          break;
      }
    } else {
      if (_socket != null) {
        try {
          final p = payload ?? const [];
          final packet = [command, p.length, ...p];
          print("[TCP_SYNC] 📤 Writing command: 0x${command.toRadixString(16).padLeft(2, '0')}");
          _socket!.add(packet);
        } catch (e) {
          print("[TCP_SYNC] ❌ writeCommand failed: $e");
        }
      }
    }
  }

  @override
  Future<Map<String, dynamic>?> readStatus() async {
    // TCP mock implementation for testing UI without real BLE
    return null;
  }

  @override
  Future<void> readBattery() async {
    writeCommand(BleCommands.getBattery);
  }
}
