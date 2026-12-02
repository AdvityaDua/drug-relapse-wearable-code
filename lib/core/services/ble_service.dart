import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../constants/commands.dart';
import '../constants/ble_uuids.dart';
import '../models/wearable_device.dart';
import 'wearable_communication_service.dart';

class BleService implements WearableCommunicationService {
  /// Set to [false] when you want to use the real ESP32 wearable.
  bool isMock = false;

  // ── ESP32 Default BLE UUIDs (Nordic UART Service) ────────────────────────
  // Feel free to change these if your custom ESP32 firmware uses different UUIDs.
  static const String espServiceUuid = BleUuids.espServiceUuid;
  static const String espRxCharacteristicUuid = BleUuids.espRxCharacteristicUuid; // TX from Phone
  static const String espTxCharacteristicUuid = BleUuids.espTxCharacteristicUuid; // RX to Phone

  // ── Scanned devices ──────────────────────────────────────────────────────
  final StreamController<List<WearableDevice>> _devicesController =
      StreamController.broadcast();
  Stream<List<WearableDevice>> get scannedDevices => _devicesController.stream;

  // ── Scanning state ────────────────────────────────────────────────────────
  final StreamController<bool> _isScanningController =
      StreamController.broadcast();
  Stream<bool> get isScanning => _isScanningController.stream;

  // ── Battery (stable – only updated on connect or real notification) ───────
  final StreamController<int> _batteryController =
      StreamController.broadcast();
  Stream<int> get batteryStream => _batteryController.stream;

  int? _batteryLevel; // cached value so it doesn't flicker
  int? get batteryLevel => _batteryLevel;

  // ── Live sensor data ──────────────────────────────────────────────────────
  final StreamController<String> _liveDataController =
      StreamController.broadcast();
  Stream<String> get liveDataStream => _liveDataController.stream;

  // ── CSV data chunks ───────────────────────────────────────────────────────
  final StreamController<String> _csvDataController =
      StreamController.broadcast();
  Stream<String> get csvDataStream => _csvDataController.stream;

  // ── Connection state ──────────────────────────────────────────────────────
  final StreamController<bool> _connectionStateController =
      StreamController.broadcast();
  Stream<bool> get connectionStateStream => _connectionStateController.stream;

  bool _connected = false;
  bool get isConnected => _connected;

  // Real BLE subscriptions (used when isMock == false)
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionStateSub;
  BluetoothDevice? _bleDevice;
  String? _connectedDeviceId;
  BluetoothCharacteristic? _writeCharacteristic;
  Future<List<BluetoothService>>? _discoverServicesFuture;

  Future<List<BluetoothService>> _getServices() {
    if (_bleDevice == null) return Future.value([]);
    _discoverServicesFuture ??= _bleDevice!.discoverServices();
    return _discoverServicesFuture!;
  }

  // Mock Mode Timers
  Timer? _mockLiveDataTimer;

  // Real BLE String Buffer for Line Accumulation
  String _readBuffer = "";

  // ─────────────────────────────────────────────────────────────────────────
  // PERMISSIONS HELPER
  // ─────────────────────────────────────────────────────────────────────────
  Future<bool> requestPermissions() async {
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.location,
      ].request();
      
      return statuses[Permission.bluetoothScan] == PermissionStatus.granted &&
          statuses[Permission.bluetoothConnect] == PermissionStatus.granted &&
          statuses[Permission.location] == PermissionStatus.granted;
    } else if (Platform.isIOS) {
      // iOS Bluetooth central permission is handled natively by CoreBluetooth 
      // when accessing Bluetooth APIs (like startScan). We do not need to block
      // on permission_handler checks here.
      return true;
    }
    return true;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SCANNING
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> startScan() async {
    if (isMock) {
      _isScanningController.add(true);
      _devicesController.add([]); // clear previous results

      // After 2 seconds, emit a fake ESP32 device in the list
      await Future.delayed(const Duration(seconds: 2));

      _devicesController.add([
        WearableDevice(
          id: 'MOCK_NUDGE_316DAC',
          name: 'NUDGE BAND-316DAC',
          rssi: -62,
        ),
      ]);
      _isScanningController.add(false);
    } else {
      // Check and request runtime permissions
      final permissionsGranted = await requestPermissions();
      if (!permissionsGranted) {
        throw Exception("Bluetooth and Location permissions are required for BLE scanning.");
      }

      // Check Bluetooth adapter state
      if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) {
        try {
          if (Platform.isAndroid) {
            await FlutterBluePlus.turnOn();
          }
        } catch (_) {}
        await Future.delayed(const Duration(milliseconds: 500));
        if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) {
          throw Exception("Bluetooth adapter is off. Please enable Bluetooth.");
        }
      }

      // Real scanning via flutter_blue_plus
      final List<WearableDevice> found = [];
      _isScanningController.add(true);
      _devicesController.add([]);

      try {
        print("[BLE_DIAGNOSTIC] Scan started");
        await _scanSubscription?.cancel();
        
        // 1. Setup subscription BEFORE starting the scan so we don't miss results
        _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
          found.clear();
          for (final r in results) {
            String name = r.advertisementData.advName;
            if (name.isEmpty) {
              name = r.device.platformName;
            }
            
            // Check if device advertises the official NUDGE BAND Service UUID (espServiceUuid: 8A6F0001-5C2E-4C89-8C67-3E6E52E10001)
            bool isNudgeService = r.advertisementData.serviceUuids.any((uuid) => 
                uuid.toString().toLowerCase() == espServiceUuid.toLowerCase());
            
            if (isNudgeService) {
              if (name.isEmpty || name == 'ESP32' || !name.toUpperCase().contains('NUDGE')) {
                final cleanId = r.device.remoteId.str.replaceAll(':', '').toUpperCase();
                final suffix = cleanId.length >= 6 ? cleanId.substring(cleanId.length - 6) : cleanId;
                name = 'NUDGE BAND-$suffix';
              }
            } else if (name.isEmpty) {
              name = 'Unknown Device';
            }

            // Diagnostic Logging
            print("[BLE_DIAGNOSTIC] Discovered device: name='$name', id='${r.device.remoteId.str}', rssi=${r.rssi}, advServices=${r.advertisementData.serviceUuids}");
            print("[BLE_DIAGNOSTIC] -> isNudgeService: $isNudgeService");

            found.add(WearableDevice(
              id: r.device.remoteId.str,
              name: name,
              rssi: r.rssi,
            ));
          }
          _devicesController.add(List.from(found));
        });

        // 2. Setup scanning state listener
        FlutterBluePlus.isScanning.listen((scanning) {
          _isScanningController.add(scanning);
        });

        // 3. Trigger the scan
        await FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));
      } catch (e) {
        _isScanningController.add(false);
        rethrow;
      }
    }
  }

  Future<void> stopScan() async {
    if (isMock) {
      _isScanningController.add(false);
    } else {
      await FlutterBluePlus.stopScan();
      await _scanSubscription?.cancel();
      _scanSubscription = null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CONNECT / DISCONNECT
  // ─────────────────────────────────────────────────────────────────────────
  Future<bool> connect(String deviceId) async {
    if (isMock) {
      await Future.delayed(const Duration(seconds: 1));
      _connected = true;
      _connectedDeviceId = deviceId;
      _connectionStateController.add(true);

      // Emit a stable battery level once (no fluctuating timer)
      _batteryLevel = 82;
      _batteryController.add(_batteryLevel!);
      return true;
    } else {
      // Real connection
      final target = BluetoothDevice(remoteId: DeviceIdentifier(deviceId));
      try {
        await _connectionStateSub?.cancel();

        print("[BLE_DIAGNOSTIC] connect() called for deviceId: $deviceId");

        // Listen for dynamic connection state changes
        _connectionStateSub = target.connectionState.listen((state) {
          print("[BLE_DIAGNOSTIC] Connection state transition: $state");
          final isNowConnected = state == BluetoothConnectionState.connected;
          if (_connected != isNowConnected) {
            _connected = isNowConnected;
            _connectionStateController.add(isNowConnected);
            if (!isNowConnected) {
              _connectedDeviceId = null;
              _writeCharacteristic = null;
              _batteryLevel = null;
              _discoverServicesFuture = null;
            }
          }
        });

        print("[BLE_DIAGNOSTIC] target.connect() called");
        _discoverServicesFuture = null; // Clear cached services before connecting
        await target.connect(license: License.nonprofit, timeout: const Duration(seconds: 15), autoConnect: false);
        print("[BLE_DIAGNOSTIC] target.connect() completed");

        _bleDevice = target;
        _connected = true;
        _connectedDeviceId = deviceId;
        _connectionStateController.add(true);

        // Request pairing/bonding on Android if needed
        if (Platform.isAndroid) {
          try {
            // await target.createBond();
          } catch (_) {}
        }

        if (Platform.isIOS) {
          // iOS requires a slight delay after connect to stabilize GATT discovery
          await Future.delayed(const Duration(milliseconds: 500));
        }

        await _fetchRealBattery();
        final ready = await _subscribeToRealData();
        
        if (!ready) {
          print("[BLE_DIAGNOSTIC] BLE ready check failed. Disconnecting.");
          await target.disconnect();
          _connected = false;
          _connectionStateController.add(false);
          return false;
        }

        print("[BLE_DIAGNOSTIC] BLE connection established and services ready.");
        return true;
      } catch (e) {
        print("[BLE_DIAGNOSTIC] ❌ Connection or setup failed: $e");
        print("[BLE_SYNC] ❌ Connection or setup failed: $e");
        _connected = false;
        _connectionStateController.add(false);
        return false;
      }
    }
  }

  Future<void> disconnect() async {
    if (isMock) {
      _connected = false;
      _connectedDeviceId = null;
      _batteryLevel = null;
      _mockLiveDataTimer?.cancel();
      _connectionStateController.add(false);
    } else {
      await _bleDevice?.disconnect();
      _bleDevice = null;
      _connected = false;
      _connectedDeviceId = null;
      _batteryLevel = null;
      _writeCharacteristic = null;
      _discoverServicesFuture = null;
      await _connectionStateSub?.cancel();
      _connectionStateSub = null;
      _connectionStateController.add(false);
    }
  }

  Timer? _flushBufferTimer;

  void _processIncomingBleData(String data) {
    _readBuffer += data;
    
    // Some firmware commands (like GET_LIVE_DATA) send CSV without a trailing \n.
    // We use a small timer to detect when the transmission burst is finished.
    // If no \n is found after 150ms of silence, we manually append one and re-process.
    _flushBufferTimer?.cancel();
    _flushBufferTimer = Timer(const Duration(milliseconds: 150), () {
      if (_readBuffer.isNotEmpty && !_readBuffer.contains('\n')) {
        _readBuffer += '\n';
        _processIncomingBleData(''); // re-trigger processing
      }
    });

    // Process complete lines
    while (_readBuffer.contains('\n')) {
      int newlineIndex = _readBuffer.indexOf('\n');
      String line = _readBuffer.substring(0, newlineIndex + 1);
      _readBuffer = _readBuffer.substring(newlineIndex + 1);
      
      final str = line.trim();
      if (str.isEmpty) continue;
      
      print("[BLE_SYNC] 📥 Processed line: \${str.length > 80 ? '\${str.substring(0, 80)}...' : str}");
      if (str.startsWith('{')) {
        print("[BLE_SYNC]   → Routed to liveDataStream");
        _liveDataController.add(str);
      } else {
        print("[BLE_SYNC]   → Routed to csvDataStream");
        // We append \n back so CSV parsing works correctly if it relies on lines
        _csvDataController.add(line);
      }
    }
    
    // Handle END_SYNC sentinel which might not have a newline
    if (_readBuffer.contains('END_SYNC')) {
      _csvDataController.add('END_SYNC');
      _readBuffer = _readBuffer.replaceAll('END_SYNC', '');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // COMMANDS
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> writeString(String text) async {
    if (isMock) {
      print("Mock writeString: $text");
      if (text.trim() == "1") {
        writeCommand(BleCommands.startCollection);
      } else if (text.trim() == "2") {
        writeCommand(BleCommands.stopCollection);
      } else if (text.trim() == "3") {
        writeCommand(BleCommands.syncData);
      }
    } else {
      if (_writeCharacteristic != null) {
        try {
          await _writeCharacteristic!.write(utf8.encode(text));
        } catch (e) {
          print("[BLE_SYNC] ❌ writeString failed: $e");
        }
      }
    }
  }

  Future<void> writeCommand(int command, [List<int>? payload]) async {
    if (isMock) {
      switch (command) {
        case BleCommands.startCollection:
          // Mock: collection started
          _mockLiveDataTimer?.cancel();
          _mockLiveDataTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
            writeCommand(BleCommands.getLiveData);
          });
          break;
        case BleCommands.stopCollection:
          // Mock: collection stopped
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
          // Emit a JSON string for easy parsing in LiveDataScreen
          _liveDataController.add(
            '{"time": \${DateTime.now().millisecondsSinceEpoch ~/ 1000}, "gsr": \${500 + rng.nextInt(20)}, "bodyTemp": 36.5, "hr": \${70 + rng.nextInt(10)}, "validHR": 1, "spo2": \${95 + rng.nextInt(5)}, "validSPO2": 1, "lsm6dsox_accel_x": 0.1, "lsm6dsox_accel_y": 0.2, "lsm6dsox_accel_z": 9.8, "lsm6dsox_gyro_x": 0.01, "lsm6dsox_gyro_y": 0.02, "lsm6dsox_gyro_z": 0.01, "lsm6dsox_temp": 28}'
          );
          break;
        case BleCommands.getBattery:
          // Refresh battery once (stable value, not random)
          if (_batteryLevel != null) {
            _batteryController.add(_batteryLevel!);
          }
          break;
      }
    } else {
      if (_writeCharacteristic != null) {
        try {
          // Send command packet: [CmdID (1B)][Length (1B)][Payload (0-32B)]
          final packet = buildPacket(command, payload);
          await _writeCharacteristic!.write(packet);
        } catch (e) {
          print("[BLE_SYNC] ❌ writeCommand failed: $e");
        }
      }
    }
  }

  /// Constructs a BLE command packet conforming to wearable firmware contract:
  /// [CmdID (1 byte)][Length (1 byte)][Payload (0–32 bytes)]
  List<int> buildPacket(int command, [List<int>? payload]) {
    List<int> p = payload ?? [];
    
    // The wearable expects an 8-byte payload for start collection (patientId as uint64_t)
    if (command == BleCommands.startCollection) {
      if (p.length < 8) {
        // Pad with zeros to make it exactly 8 bytes
        p = List<int>.from(p)..addAll(List<int>.filled(8 - p.length, 0));
      } else if (p.length > 8) {
        p = p.sublist(0, 8);
      }
    }
    
    return [command, p.length, ...p];
  }

  @override
  Future<Map<String, dynamic>?> readStatus() async {
    if (isMock) {
      return {'isCollecting': false, 'patientId': null};
    }
    if (_bleDevice == null || !_connected) return null;

    try {
      final services = await _getServices();
      for (final s in services) {
        if (s.uuid.toString().toLowerCase() == espServiceUuid.toLowerCase()) {
          for (final c in s.characteristics) {
            if (c.uuid.toString().toLowerCase() == BleUuids.espStatusCharacteristicUuid.toLowerCase()) {
              final value = await c.read();
              if (value.length >= 9) {
                bool isCollecting = value[0] == 1;
                // Decode bytes 1-8 to string and strip null terminators
                String patientId = utf8.decode(value.sublist(1, 9), allowMalformed: true).replaceAll('\x00', '');
                return {'isCollecting': isCollecting, 'patientId': patientId.isNotEmpty ? patientId : null};
              }
              break;
            }
          }
        }
      }
    } catch (e) {
      print("[BLE_SYNC] ❌ Failed to read status: $e");
    }
    return null;
  }

  @override
  Future<void> readBattery() async {
    if (isMock) {
      if (_batteryLevel != null) {
        _batteryController.add(_batteryLevel!);
      }
      return;
    }
    await writeCommand(BleCommands.getBattery);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // REAL BLE HELPENS
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _fetchRealBattery() async {
    if (_bleDevice == null) return;
    try {
      final services = await _getServices();
      bool foundBattery = false;

      // 1. Primary: Search for custom NUDGE BAND battery characteristic under custom service
      for (final s in services) {
        if (s.uuid.toString().toLowerCase() == BleUuids.espServiceUuid.toLowerCase()) {
          for (final c in s.characteristics) {
            if (c.uuid.toString().toLowerCase() == BleUuids.espBatteryCharacteristicUuid.toLowerCase()) {
              foundBattery = true;
              print("[BLE_SYNC] ✅ Found custom NUDGE BAND battery characteristic: ${c.uuid}");
              try {
                final value = await c.read();
                if (value.isNotEmpty) {
                  _batteryLevel = value.first;
                  _batteryController.add(_batteryLevel!);
                }
              } catch (e) {
                print("[BLE_SYNC] ⚠️ Could not read custom battery value: $e");
              }
              try {
                await c.setNotifyValue(true);
                c.onValueReceived.listen((v) {
                  if (v.isNotEmpty) {
                    _batteryLevel = v.first;
                    _batteryController.add(_batteryLevel!);
                  }
                });
              } catch (e) {
                print("[BLE_SYNC] ⚠️ Could not subscribe to custom battery notifications: $e");
              }
              break;
            }
          }
        }
        if (foundBattery) break;
      }

      // 2. Fallback: Search for standard BLE Battery Service (0x180F / 0x2A19)
      if (!foundBattery) {
        for (final s in services) {
          if (s.uuid.toString().toLowerCase() == BleUuids.batteryServiceUuid.toLowerCase()) {
            for (final c in s.characteristics) {
              if (c.uuid.toString().toLowerCase() == BleUuids.batteryLevelCharacteristicUuid.toLowerCase()) {
                print("[BLE_SYNC] ⚠️ Found fallback standard battery characteristic: ${c.uuid}");
                final value = await c.read();
                if (value.isNotEmpty) {
                  _batteryLevel = value.first;
                  _batteryController.add(_batteryLevel!);
                }
                await c.setNotifyValue(true);
                c.onValueReceived.listen((v) {
                  if (v.isNotEmpty) {
                    _batteryLevel = v.first;
                    _batteryController.add(_batteryLevel!);
                  }
                });
                break;
              }
            }
          }
        }
      }
    } catch (e) {
      print("[BLE_SYNC] ❌ Failed to fetch battery: $e");
    }
  }

  Future<bool> _subscribeToRealData() async {
    if (_bleDevice == null) return false;
    try {
      final services = await _getServices();
      bool foundWriteChar = false;
      bool foundNotifyChar = false;

      // 1. Search for custom UART characteristics
      for (final s in services) {
        if (s.uuid.toString().toLowerCase() == espServiceUuid.toLowerCase()) {
          for (final c in s.characteristics) {
            final cUuid = c.uuid.toString().toLowerCase();
            
            // RX characteristic (Phone -> ESP32)
            if (cUuid == espRxCharacteristicUuid.toLowerCase()) {
              _writeCharacteristic = c;
              foundWriteChar = true;
              print("[BLE_SYNC] ✅ Found custom ESP32 write characteristic");
            }
            // TX characteristic (ESP32 -> Phone)
            else if (cUuid == espTxCharacteristicUuid.toLowerCase()) {
              try {
                await c.setNotifyValue(true);
                c.onValueReceived.listen((value) {
                  if (value.isNotEmpty) {
                    _processIncomingBleData(String.fromCharCodes(value));
                  }
                });
                foundNotifyChar = true;
                print("[BLE_SYNC] ✅ Found and subscribed to custom ESP32 notify characteristic");
              } catch (e) {
                print("[BLE_SYNC] ❌ Failed to subscribe to custom notify: $e");
              }
            }
          }
        }
      }

      if (!foundWriteChar) {
        print("[BLE_SYNC] ⚠️ Custom ESP32 write characteristic NOT found, searching fallbacks...");
      }
      if (!foundNotifyChar) {
        print("[BLE_SYNC] ⚠️ Custom ESP32 notify characteristic NOT found, searching fallbacks...");
      }

      // Fallback: If we didn't find the specific ESP32 UART write characteristic,
      // search all characteristics of all services for one that supports write.
      if (_writeCharacteristic == null) {
        for (final s in services) {
          for (final c in s.characteristics) {
            // Ignore standard 16-bit GATT UUIDs
            bool isCustomUuid = c.uuid.toString().length > 8 && !c.uuid.toString().startsWith("0000");
            if (isCustomUuid && (c.properties.write || c.properties.writeWithoutResponse)) {
              print("[BLE_SYNC] ⚠️ Falling back to writable characteristic ${c.uuid}");
              _writeCharacteristic = c;
              break;
            }
          }
          if (_writeCharacteristic != null) break;
        }
      }

      // Fallback: If we don't have a notification subscription active but we found a fallback TX, 
      // let's listen to the first characteristic that supports notify/indicate
      bool hasNotifySubscribed = foundNotifyChar;

      if (!hasNotifySubscribed) {
        print("[BLE_SYNC] ⚠️ No notify subscription yet, searching for fallback notify characteristic...");
        for (final s in services) {
          if (s.uuid.toString().toLowerCase() == BleUuids.batteryServiceUuid.toLowerCase()) continue;
          for (final c in s.characteristics) {
            if (c.properties.notify || c.properties.indicate) {
              try {
                await c.setNotifyValue(true);
                print("[BLE_SYNC] ✅ Fallback: subscribed to notify characteristic ${c.uuid}");
              } catch (e) {
                print("[BLE_SYNC] ❌ Fallback: failed to subscribe to notify characteristic ${c.uuid}, error: $e");
                continue;
              }
              c.onValueReceived.listen((value) {
                if (value.isNotEmpty) {
                  _processIncomingBleData(String.fromCharCodes(value));
                }
              });
              hasNotifySubscribed = true;
              break;
            }
          }
          if (hasNotifySubscribed) break;
        }
      }

      if (!hasNotifySubscribed) {
        print("[BLE_DIAGNOSTIC] CRITICAL: No notify characteristic found at all! Data sync will NOT work.");
        print("[BLE_SYNC] ❌ CRITICAL: No notify characteristic found at all! Data sync will NOT work.");
        return false;
      }

      print("[BLE_DIAGNOSTIC] Setup complete. Write: ${_writeCharacteristic != null ? '✅' : '❌'}, Notify: ${hasNotifySubscribed ? '✅' : '❌'}");
      print("[BLE_SYNC] Setup complete. Write: ${_writeCharacteristic != null ? '✅' : '❌'}, Notify: ${hasNotifySubscribed ? '✅' : '❌'}");
      return _writeCharacteristic != null && hasNotifySubscribed;
    } catch (e) {
      print("[BLE_DIAGNOSTIC] Failed to discover/subscribe services: $e");
      print("[BLE_SYNC] ❌ Failed to discover/subscribe services: $e");
      return false;
    }
  }
}
