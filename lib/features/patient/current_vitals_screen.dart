import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/commands.dart';
import '../../core/services/providers.dart';
import '../../core/utils/ppg_smoother.dart';

class CurrentVitalsScreen extends ConsumerStatefulWidget {
  const CurrentVitalsScreen({super.key});

  @override
  ConsumerState<CurrentVitalsScreen> createState() => _CurrentVitalsScreenState();
}

class _CurrentVitalsScreenState extends ConsumerState<CurrentVitalsScreen> {
  DateTime? _lastUpdatedTime;
  bool _isRefreshing = false;

  /// Auto-polling timer: sends getLiveData (0x06) every 2 seconds
  Timer? _autoPollingTimer;

  /// Subscription to csvDataStream for parsing real wearable CSV responses
  StreamSubscription<String>? _csvSubscription;

  /// Latest vitals parsed from CSV data (used when firmware sends CSV instead of JSON)
  Map<String, dynamic>? _latestCsvVitals;
  
  /// Utility to smooth PPG data jumps
  final PpgSmoother _ppgSmoother = PpgSmoother();
  
  /// Track the last raw JSON string we processed so we don't re-smooth on every rebuild
  String? _lastProcessedRawString;
  Map<String, dynamic>? _lastProcessedVitals;

  /// CSV column order matching the wearable firmware output:
  /// time, gsr, bodyTemp, hr, validHR, spo2, validSPO2,
  /// accel_x, accel_y, accel_z, gyro_x, gyro_y, gyro_z, lsm6dsox_temp
  static const List<String> _csvColumns = [
    'time', 'gsr', 'bodyTemp', 'hr', 'validHR', 'spo2', 'validSPO2',
    'lsm6dsox_accel_x', 'lsm6dsox_accel_y', 'lsm6dsox_accel_z',
    'lsm6dsox_gyro_x', 'lsm6dsox_gyro_y', 'lsm6dsox_gyro_z', 'lsm6dsox_temp',
  ];

  @override
  void initState() {
    super.initState();
    _ppgSmoother.reset();
    // Kick off auto-polling after the first frame so ref is available
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startAutoPollingIfConnected();
    });
  }

  @override
  void dispose() {
    _stopAutoPolling();
    super.dispose();
  }

  /// Starts the 2-second auto-polling timer if the device is connected.
  void _startAutoPollingIfConnected() {
    final wearableService = ref.read(wearableServiceProvider);
    final isConnectedAsync = ref.read(connectionStateProvider);
    final isConnected = (isConnectedAsync.value ?? false) || wearableService.isConnected;

    if (isConnected) {
      _startAutoPolling();
    }
  }

  /// Starts the recurring timer that sends BLE command 0x06 every 2 seconds.
  /// Also subscribes to csvDataStream to parse CSV responses from the wearable.
  void _startAutoPolling() {
    // Avoid duplicate timers
    if (_autoPollingTimer != null && _autoPollingTimer!.isActive) return;

    // Reset smoother for new polling session
    _ppgSmoother.reset();

    // Subscribe to csvDataStream to capture CSV-formatted vitals from real hardware
    _csvSubscription?.cancel();
    final wearableService = ref.read(wearableServiceProvider);
    _csvSubscription = wearableService.csvDataStream.listen((csvChunk) {
      _parseCsvVitals(csvChunk);
    });

    // Fire one request immediately if we are the active screen
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      _sendLiveDataCommand();
    }
    
    // Repeat every 2 seconds, but ONLY if this screen is actively visible to the user
    _autoPollingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _sendLiveDataCommand();
      }
    });
    print('[CHECK_VITALS] Auto-polling started (every 2s)');
  }

  /// Stops the auto-polling timer and CSV subscription.
  void _stopAutoPolling() {
    _autoPollingTimer?.cancel();
    _autoPollingTimer = null;
    _csvSubscription?.cancel();
    _csvSubscription = null;
    print('[CHECK_VITALS] Auto-polling stopped');
  }

  /// Parses a CSV line from the wearable into a vitals map.
  /// Example input: "272,16376,31.33,0,0,0,0.12,-0.06,9.98,0.55,0.68,-0.02,33.72"
  void _parseCsvVitals(String csvChunk) {
    print('[CHECK_VITALS] Raw chunk received: $csvChunk');
    // The wearable may send multiple lines; take the last complete line
    final lines = csvChunk.trim().split('\n');
    for (final line in lines.reversed) {
      final trimmed = line.trim();
      // Skip header rows or empty lines
      if (trimmed.isEmpty || trimmed.startsWith('time') || trimmed.startsWith('END_SYNC')) continue;

      final parts = trimmed.split(',');
      print('[CHECK_VITALS] Checking line with ${parts.length} parts (expected ${_csvColumns.length})');
      if (parts.length >= _csvColumns.length) {
        try {
          final Map<String, dynamic> vitals = {};
          for (int i = 0; i < _csvColumns.length; i++) {
            vitals[_csvColumns[i]] = num.tryParse(parts[i].trim()) ?? 0;
          }
          
          // Apply smoothing to CSV-based vitals
          vitals['hr'] = _ppgSmoother.smoothHR(vitals['hr'] as num?) ?? vitals['hr'];
          vitals['spo2'] = _ppgSmoother.smoothSPO2(vitals['spo2'] as num?) ?? vitals['spo2'];

          if (mounted) {
            setState(() {
              _latestCsvVitals = vitals;
              _lastUpdatedTime = DateTime.now();
            });
          }
          print('[CHECK_VITALS] Parsed CSV vitals: HR=${vitals['hr']}, SpO2=${vitals['spo2']}, Temp=${vitals['bodyTemp']}, GSR=${vitals['gsr']}');
          return; // Successfully parsed the latest line
        } catch (e) {
          print('[CHECK_VITALS] Failed to parse CSV line: $e');
        }
      } else {
        print('[CHECK_VITALS] Line ignored because it only has ${parts.length} columns, expected ${_csvColumns.length}. Line: $trimmed');
      }
    }
  }

  /// Sends a single getLiveData (0x06) command to the wearable.
  Future<void> _sendLiveDataCommand() async {
    try {
      final wearableService = ref.read(wearableServiceProvider);
      await wearableService.writeCommand(BleCommands.getLiveData);
    } catch (e) {
      print('[CHECK_VITALS] Failed to send getLiveData: $e');
    }
  }

  Future<void> _requestLiveData() async {
    if (_isRefreshing) return;
    setState(() {
      _isRefreshing = true;
    });

    try {
      final wearableService = ref.read(wearableServiceProvider);
      // Use existing BleCommands.getLiveData (0x06) command
      await wearableService.writeCommand(BleCommands.getLiveData);
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final patient = ref.watch(patientProvider);
    final isConnectedAsync = ref.watch(connectionStateProvider);
    final isConnected = isConnectedAsync.value ?? ref.watch(wearableServiceProvider).isConnected;
    final liveDataAsync = ref.watch(liveDataProvider);
    final batteryAsync = ref.watch(batteryProvider);

    // Reactively start/stop auto-polling when connection state changes
    ref.listen<AsyncValue<bool>>(connectionStateProvider, (previous, next) {
      final wasConnected = previous?.value ?? false;
      final nowConnected = next.value ?? false;
      if (nowConnected && !wasConnected) {
        _startAutoPolling();
      } else if (!nowConnected && wasConnected) {
        _stopAutoPolling();
      }
    });

    // Patient Safety: If no patient is selected, block access and display banner
    if (patient == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: const Color(0xFF1B2A47),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.pop(),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFF1F2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.person_off_outlined, size: 48, color: Color(0xFFC32A1F)),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'No Patient Selected',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1B2A47)),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Please select a patient first before checking live vitals.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => context.push('/select_patient'),
                    icon: const Icon(Icons.person_search_outlined),
                    label: const Text('Select Patient'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC32A1F),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Extract live sensor readings map from liveDataProvider (JSON mode)
    Map<String, dynamic>? vitalsMap;
    String? rawStreamError;

    liveDataAsync.when(
      data: (rawString) {
        if (rawString.isNotEmpty) {
          try {
            if (rawString != _lastProcessedRawString) {
              final decoded = jsonDecode(rawString);
              if (decoded is Map<String, dynamic>) {
                // Apply PPG smoothing here only once per incoming JSON string
                decoded['hr'] = _ppgSmoother.smoothHR(decoded['hr'] as num?) ?? decoded['hr'];
                decoded['spo2'] = _ppgSmoother.smoothSPO2(decoded['spo2'] as num?) ?? decoded['spo2'];
                
                _lastProcessedVitals = decoded;
                _lastProcessedRawString = rawString;
                // Defer setting state during build, we just update local cache which is fine
              }
            }
            vitalsMap = _lastProcessedVitals;
            _lastUpdatedTime = DateTime.now();
          } catch (_) {
            rawStreamError = 'Malformed sensor data format';
          }
        }
      },
      error: (err, stack) {
        rawStreamError = 'Error reading stream from wearable';
      },
      loading: () {},
    );

    // Fallback: Use CSV-parsed vitals if JSON stream has no data
    // (Real wearable firmware sends CSV via csvDataStream, not JSON via liveDataStream)
    if (vitalsMap == null && _latestCsvVitals != null) {
      vitalsMap = _latestCsvVitals;
      rawStreamError = null; // Clear any error since we have valid CSV data
    }

    // Parse available vital values from incoming packet
    num? hrValue = vitalsMap?['hr'] as num?;
    num? validHR = vitalsMap?['validHR'] as num?;
    num? spo2Value = vitalsMap?['spo2'] as num?;
    num? validSPO2 = vitalsMap?['validSPO2'] as num?;
    num? tempValue = (vitalsMap?['bodyTemp'] ?? vitalsMap?['temp']) as num?;
    num? gsrValue = vitalsMap?['gsr'] as num?;
    num? packetTime = vitalsMap?['time'] as num?;

    // Parse IMU values
    num? accelX = vitalsMap?['lsm6dsox_accel_x'] as num?;
    num? accelY = vitalsMap?['lsm6dsox_accel_y'] as num?;
    num? accelZ = vitalsMap?['lsm6dsox_accel_z'] as num?;
    num? gyroX = vitalsMap?['lsm6dsox_gyro_x'] as num?;
    num? gyroY = vitalsMap?['lsm6dsox_gyro_y'] as num?;
    num? gyroZ = vitalsMap?['lsm6dsox_gyro_z'] as num?;
    num? boardTemp = vitalsMap?['lsm6dsox_temp'] as num?;

    String formatTime(DateTime dt) {
      final hourInt = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
      final hour = hourInt.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      final second = dt.second.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute:$second $period';
    }

    String timestampStr = 'Waiting...';
    if (packetTime != null && packetTime > 0) {
      final dt = DateTime.fromMillisecondsSinceEpoch(packetTime.toInt() * 1000);
      timestampStr = formatTime(dt);
    } else if (_lastUpdatedTime != null) {
      timestampStr = formatTime(_lastUpdatedTime!);
    }

    final bool hasData = vitalsMap != null && (hrValue != null || spo2Value != null || tempValue != null || gsrValue != null);

    // The MAX30102 sensor sets validHR=0 and validSPO2=0 when it cannot detect skin reflection (i.e. not worn).
    // We use this as a robust "is worn" indicator.
    final bool isWorn = !(vitalsMap != null && validHR == 0 && validSPO2 == 0);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: const Color(0xFF1B2A47),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          if (isConnected)
            IconButton(
              icon: _isRefreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFC32A1F)),
                    )
                  : const Icon(Icons.refresh, color: Color(0xFFC32A1F)),
              onPressed: _isRefreshing ? null : _requestLiveData,
              tooltip: 'Refresh Vitals',
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- Header ---
              RichText(
                text: const TextSpan(
                  text: 'Check ',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1B2A47),
                    letterSpacing: -0.5,
                  ),
                  children: [
                    TextSpan(
                      text: 'Vitals',
                      style: TextStyle(
                        color: Color(0xFFC32A1F),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Doctor validation screen for current wearable sensor readings.',
                style: TextStyle(
                  fontSize: 15,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 20),

              // --- Patient Context Card ---
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFEE2E2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.person, color: Color(0xFFC32A1F), size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Target Patient',
                            style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            patient.name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B2A47),
                            ),
                          ),
                          Text(
                            'ID: ${patient.id}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // --- Connection Status Card ---
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isConnected ? const Color(0xFFECFDF5) : const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isConnected ? const Color(0xFFA7F3D0) : const Color(0xFFFECDD3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isConnected ? const Color(0xFF10B981) : const Color(0xFFC32A1F),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isConnected ? 'NUDGE BAND Connected' : 'NUDGE BAND Not Connected',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: isConnected ? const Color(0xFF065F46) : const Color(0xFF991B1B),
                        ),
                      ),
                    ),
                    if (isConnected) ...[
                      if (batteryAsync.value != null)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                batteryAsync.value! > 20 ? Icons.battery_full : Icons.battery_alert,
                                size: 14,
                                color: batteryAsync.value! > 20 ? const Color(0xFF059669) : const Color(0xFFC32A1F),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${batteryAsync.value}%',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: batteryAsync.value! > 20 ? const Color(0xFF0F172A) : const Color(0xFFC32A1F),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (hasData)
                        Text(
                          'Last updated: $timestampStr',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF047857),
                          ),
                        ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // --- READINGS & STATES ---

              // STATE 1: DISCONNECTED
              if (!isConnected) ...[
                Container(
                  padding: const EdgeInsets.all(24),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFF1F2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.watch_off_outlined, size: 40, color: Color(0xFFC32A1F)),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'NUDGE BAND Not Connected',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1B2A47)),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Please assign and connect a NUDGE BAND device to view live vitals.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: () => context.push('/assign_device'),
                        icon: const Icon(Icons.watch_outlined),
                        label: const Text('Assign Device'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFC32A1F),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                ),
              ]
              // STATE 2: CONNECTED + WAITING FOR DATA
              else if (!hasData && rawStreamError == null) ...[
                Container(
                  padding: const EdgeInsets.all(28),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      const CircularProgressIndicator(color: Color(0xFFC32A1F)),
                      const SizedBox(height: 18),
                      const Text(
                        'Waiting for wearable data...',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1B2A47)),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Requesting current sensor readings from connected NUDGE BAND.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: _isRefreshing ? null : _requestLiveData,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Request Vitals'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFC32A1F),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                ),
              ]
              // STATE 3: CONNECTED + STREAM ERROR
              else if (rawStreamError != null) ...[
                Container(
                  padding: const EdgeInsets.all(24),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFECDD3)),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.error_outline, size: 40, color: Color(0xFFC32A1F)),
                      const SizedBox(height: 12),
                      const Text(
                        'Unable to parse vitals',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1B2A47)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        rawStreamError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _requestLiveData,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Retry'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFC32A1F),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                ),
              ]
              // STATE 4: CONNECTED + DATA AVAILABLE
              else ...[
                if (!isWorn)
                  Container(
                    margin: const EdgeInsets.only(bottom: 20),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFDBA74)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: Color(0xFFEA580C), size: 24),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Text(
                            'Device does not appear to be worn. Please wear the NUDGE BAND securely on the wrist to see live vitals.',
                            style: TextStyle(
                              color: Color(0xFF9A3412),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                _buildVitalCard(
                  icon: Icons.favorite_rounded,
                  iconBgColor: const Color(0xFFFEE2E2),
                  iconColor: const Color(0xFFC32A1F),
                  title: 'Heart Rate (MAX30102)',
                  value: (hrValue != null && hrValue > 0) ? '$hrValue' : null,
                  unit: 'bpm',
                  isValid: validHR == null || validHR == 1,
                ),
                const SizedBox(height: 14),
                _buildVitalCard(
                  icon: Icons.air_rounded,
                  iconBgColor: const Color(0xFFEFF6FF),
                  iconColor: const Color(0xFF2563EB),
                  title: 'Blood Oxygen (MAX30102)',
                  value: (spo2Value != null && spo2Value > 0) ? '$spo2Value' : null,
                  unit: '%',
                  isValid: validSPO2 == null || validSPO2 == 1,
                ),
                const SizedBox(height: 14),
                _buildVitalCard(
                  icon: Icons.thermostat_rounded,
                  iconBgColor: const Color(0xFFFFF1F2),
                  iconColor: const Color(0xFFE11D48),
                  title: 'Body Temperature',
                  value: tempValue?.toStringAsFixed(1),
                  unit: '°C',
                  isValid: true,
                ),
                const SizedBox(height: 14),
                _buildVitalCard(
                  icon: Icons.show_chart_rounded,
                  iconBgColor: const Color(0xFFECFDF5),
                  iconColor: const Color(0xFF059669),
                  title: 'GSR (Skin Conductance)',
                  value: gsrValue != null ? '$gsrValue' : null,
                  unit: 'µS',
                  isValid: true,
                ),

                // ── IMU SECTION ──
                const SizedBox(height: 28),
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 12),
                  child: Text(
                    'IMU Sensors (LSM6DSOX)',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1B2A47),
                      letterSpacing: -0.3,
                    ),
                  ),
                ),

                // Accelerometer Card
                _buildImuCard(
                  icon: Icons.vibration_rounded,
                  iconBgColor: const Color(0xFFFFF7ED),
                  iconColor: const Color(0xFFEA580C),
                  title: 'Accelerometer',
                  xValue: accelX,
                  yValue: accelY,
                  zValue: accelZ,
                  unit: 'm/s²',
                ),
                const SizedBox(height: 14),

                // Gyroscope Card
                _buildImuCard(
                  icon: Icons.rotate_right_rounded,
                  iconBgColor: const Color(0xFFF5F3FF),
                  iconColor: const Color(0xFF7C3AED),
                  title: 'Gyroscope',
                  xValue: gyroX,
                  yValue: gyroY,
                  zValue: gyroZ,
                  unit: '°/s',
                ),
                const SizedBox(height: 14),

                // Board Temperature Card
                _buildVitalCard(
                  icon: Icons.memory_rounded,
                  iconBgColor: const Color(0xFFF1F5F9),
                  iconColor: const Color(0xFF475569),
                  title: 'Board Temp (LSM6DSOX)',
                  value: boardTemp?.toStringAsFixed(1),
                  unit: '°C',
                  isValid: true,
                ),
              ],

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVitalCard({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String? value,
    required String unit,
    required bool isValid,
  }) {
    final bool isAvailable = value != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: iconBgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1B2A47),
                  ),
                ),
                const SizedBox(height: 4),
                if (isAvailable)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        value,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B2A47),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        unit,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  )
                else
                  const Text(
                    'Waiting for reading...',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
              ],
            ),
          ),
          // Status Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isAvailable
                  ? (isValid ? const Color(0xFFECFDF5) : const Color(0xFFFFF1F2))
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              isAvailable
                  ? (isValid ? 'Normal' : 'Signal Warning')
                  : 'Pending',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isAvailable
                    ? (isValid ? const Color(0xFF059669) : const Color(0xFFC32A1F))
                    : const Color(0xFF94A3B8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Builds a card for 3-axis IMU sensor data (accelerometer / gyroscope).
  Widget _buildImuCard({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required num? xValue,
    required num? yValue,
    required num? zValue,
    required String unit,
  }) {
    final bool isAvailable = xValue != null || yValue != null || zValue != null;

    Widget buildAxisChip(String axis, num? value, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              axis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              value?.toStringAsFixed(2) ?? '--',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1B2A47),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: iconBgColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1B2A47),
                  ),
                ),
              ),
              Text(
                unit,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isAvailable)
            Row(
              children: [
                Expanded(child: buildAxisChip('X', xValue, const Color(0xFFEF4444))),
                const SizedBox(width: 8),
                Expanded(child: buildAxisChip('Y', yValue, const Color(0xFF22C55E))),
                const SizedBox(width: 8),
                Expanded(child: buildAxisChip('Z', zValue, const Color(0xFF3B82F6))),
              ],
            )
          else
            const Text(
              'Waiting for reading...',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF94A3B8),
              ),
            ),
        ],
      ),
    );
  }
}
