import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/wearable_device.dart';
import '../../core/models/patient.dart';
import '../../core/services/providers.dart';

class AssignDeviceScreen extends ConsumerStatefulWidget {
  const AssignDeviceScreen({super.key});

  @override
  ConsumerState<AssignDeviceScreen> createState() => _AssignDeviceScreenState();
}

class _AssignDeviceScreenState extends ConsumerState<AssignDeviceScreen> {
  String? _connectingDeviceId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startBleScan();
    });
  }

  bool _isNudgeBand(WearableDevice device) {
    final nameUpper = device.name.toUpperCase().trim();
    return nameUpper.startsWith('NUDGE BAND') || nameUpper.contains('NUDGE BAND');
  }

  Future<void> _startBleScan() async {
    setState(() {
      _errorMessage = null;
    });

    final wearableService = ref.read(wearableServiceProvider);
    try {
      await wearableService.startScan();
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  Future<void> _handleConnect(WearableDevice device) async {
    final selectedPatient = ref.read(patientProvider);
    if (selectedPatient == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a patient first before assigning a device.'),
          backgroundColor: Color(0xFFC32A1F),
        ),
      );
      return;
    }

    if (_connectingDeviceId != null) return;

    setState(() {
      _connectingDeviceId = device.id;
      _errorMessage = null;
    });

    final wearableService = ref.read(wearableServiceProvider);

    try {
      final success = await wearableService.connect(device.id);

      if (!mounted) return;

      setState(() {
        _connectingDeviceId = null;
      });

      if (success) {
        try {
          final dataService = ref.read(dataServiceProvider);
          final updatedPatient = await dataService.updatePatientDevice(selectedPatient.id, device.id);
          
          ref.read(patientProvider.notifier).setPatient(updatedPatient);
          await ref.read(patientsListProvider.notifier).refresh();
          
          ref.read(sessionManagerProvider.notifier).setPatient(updatedPatient);

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Successfully connected to ${device.name} for ${updatedPatient.name}.'),
              backgroundColor: const Color(0xFF15803D),
            ),
          );
        } catch (e) {
          await wearableService.disconnect();
          setState(() {
            _errorMessage = 'Connected via BLE, but failed to assign device to patient: ${e.toString().replaceAll('Exception: ', '')}';
          });
        }
      } else {
        setState(() {
          _errorMessage = 'Unable to connect to ${device.name}. Connection timed out or failed.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connectingDeviceId = null;
        _errorMessage = 'Connection failed: ${e.toString().replaceAll('Exception: ', '')}';
      });
    }
  }

  Future<void> _handleDisconnect() async {
    final wearableService = ref.read(wearableServiceProvider);
    await wearableService.disconnect();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Device disconnected.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedPatient = ref.watch(patientProvider);
    final isConnectedAsync = ref.watch(connectionStateProvider);
    final isScanningAsync = ref.watch(isScanningProvider);
    final scannedDevicesAsync = ref.watch(scannedDevicesProvider);
    final allPatientsAsync = ref.watch(patientsListProvider);
    final batteryAsync = ref.watch(batteryProvider);

    final isConnected = isConnectedAsync.value ?? ref.watch(wearableServiceProvider).isConnected;
    final isScanning = isScanningAsync.value ?? false;
    final scannedDevices = scannedDevicesAsync.value ?? [];
    final allPatients = allPatientsAsync.value ?? [];

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leadingWidth: 70,
        leading: Padding(
          padding: const EdgeInsets.only(left: 20.0, top: 8.0, bottom: 8.0),
          child: InkWell(
            onTap: () => context.pop(),
            borderRadius: BorderRadius.circular(30),
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xFFFFF1F2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.arrow_back, color: Color(0xFFC32A1F), size: 22),
            ),
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFDF2F8), // Soft pinkish top left
              Color(0xFFF8FAFC), // White/slate body
              Color(0xFFEFF6FF), // Soft blue bottom right
            ],
            stops: [0.0, 0.4, 1.0],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // --- Header ---
                RichText(
                  text: const TextSpan(
                    text: 'Connect ',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.5,
                      fontFamily: 'Inter',
                    ),
                    children: [
                      TextSpan(
                        text: 'Device',
                        style: TextStyle(
                          color: Color(0xFFC32A1F),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pair and manage your NUDGE band',
                  style: TextStyle(
                    fontSize: 16,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 28),

                // --- Patient Context Card ---
                if (selectedPatient == null)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, color: Color(0xFFC32A1F)),
                            SizedBox(width: 10),
                            Text(
                              'No Patient Selected',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFFC32A1F)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Please select a patient first before assigning a device.',
                          style: TextStyle(color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => context.push('/select_patient'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFC32A1F),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Select Patient'),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFF6F8), Color(0xFFFFF1F2)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFECDD3).withOpacity(0.4),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: const BoxDecoration(
                            color: Color(0xFFFEE2E2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.person, color: Color(0xFFC32A1F), size: 28),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Target Patient',
                                style: TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                selectedPatient.name,
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                              ),
                              Text(
                                'ID: ${selectedPatient.id}',
                                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 32),

                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: Color(0xFFC32A1F), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(color: Color(0xFFC32A1F), fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // --- CONNECTED DEVICES SECTION ---
                Row(
                  children: [
                    const Text(
                      'CONNECTED DEVICE',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF64748B),
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isConnected)
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF22C55E),
                          shape: BoxShape.circle,
                        ),
                      ),
                    const Spacer(),
                    if (isConnected)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          '1 device connected',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                if (isConnected)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4), // Mint background
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFBBF7D0), width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFBBF7D0).withOpacity(0.3),
                          blurRadius: 15,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            color: Color(0xFFDCFCE7),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.watch, color: Color(0xFF15803D), size: 28),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'NUDGE BAND',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'In Use',
                                      style: TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.bold, fontSize: 11),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.5),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Row(
                                      children: [
                                        Icon(Icons.bluetooth, size: 12, color: Color(0xFF64748B)),
                                        SizedBox(width: 4),
                                        Text(
                                          'Connected',
                                          style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600, fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (batteryAsync.value != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(
                                      batteryAsync.value! > 20 ? Icons.battery_full : Icons.battery_alert,
                                      size: 14,
                                      color: batteryAsync.value! > 20 ? const Color(0xFF15803D) : const Color(0xFFC32A1F),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Battery: ${batteryAsync.value}%',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: batteryAsync.value! > 20 ? const Color(0xFF15803D) : const Color(0xFFC32A1F),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _handleDisconnect,
                          icon: const Icon(Icons.power_settings_new, size: 16),
                          label: const Text('Disconnect'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFC32A1F),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFFFECDD3), width: 1.5),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.bluetooth_disabled_outlined, color: Color(0xFF94A3B8)),
                        SizedBox(width: 12),
                        Text(
                          'No device currently connected.',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 14, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 32),

                // --- AVAILABLE BLUETOOTH DEVICES SECTION ---
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'AVAILABLE BLUETOOTH DEVICES',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF64748B),
                          letterSpacing: 1.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isScanning) ...[
                      const SizedBox(width: 8),
                      Row(
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF3B82F6)),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Scanning for devices...',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF64748B),
                            ),
                          )
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),

                if (scannedDevices.isEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(32),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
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
                      children: [
                        Icon(
                          isScanning ? Icons.bluetooth_searching : Icons.bluetooth_searching_outlined,
                          size: 48,
                          color: const Color(0xFFCBD5E1),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          isScanning ? 'Scanning for nearby BLE devices...' : 'No Bluetooth devices discovered.',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Ensure your NUDGE BAND hardware is powered on and within range.',
                          style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        if (!isScanning)
                          ElevatedButton.icon(
                            onPressed: _startBleScan,
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('Start Scan'),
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
                ] else ...[
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: scannedDevices.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final device = scannedDevices[index];
                      final isValidNudge = _isNudgeBand(device);
                      final isConnectingThis = _connectingDeviceId == device.id;
                      
                      Patient? assignedPatient;
                      if (selectedPatient != null) {
                        final otherPatientsWithDevice = allPatients.where((p) => p.deviceId == device.id && p.id != selectedPatient.id);
                        if (otherPatientsWithDevice.isNotEmpty) {
                          assignedPatient = otherPatientsWithDevice.first;
                        }
                      }
                      final isAssignedToOther = assignedPatient != null;

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isValidNudge ? const Color(0xFFFECDD3) : const Color(0xFFF1F5F9),
                            width: isValidNudge ? 1.5 : 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isValidNudge ? const Color(0xFFFECDD3).withOpacity(0.3) : Colors.black.withOpacity(0.02),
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
                              decoration: BoxDecoration(
                                color: isValidNudge ? const Color(0xFFFEE2E2) : const Color(0xFFEFF6FF),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isValidNudge ? Icons.watch : Icons.bluetooth,
                                color: isValidNudge ? const Color(0xFFC32A1F) : const Color(0xFF3B82F6),
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    device.name.isNotEmpty ? device.name : 'Unknown BLE Device',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: isValidNudge ? const Color(0xFF0F172A) : const Color(0xFF334155),
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Signal: ${device.rssi} dBm',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            if (isValidNudge) ...[
                              if (isAssignedToOther) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Text(
                                    'Assigned to\n${assignedPatient!.name}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF64748B),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ] else ...[
                                ElevatedButton.icon(
                                  onPressed: (selectedPatient == null || _connectingDeviceId != null || isConnected)
                                      ? null
                                      : () => _handleConnect(device),
                                  icon: isConnectingThis 
                                    ? const SizedBox(width: 0, height: 0) 
                                    : const Icon(Icons.link, size: 16),
                                  label: isConnectingThis
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                        )
                                      : const Text('Connect'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFC32A1F),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                  ),
                                ),
                              ],
                            ] else ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'Unsupported',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ],

                const SizedBox(height: 24),

                // --- INFO CARD ---
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, color: Color(0xFF3B82F6)),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Make sure your NUDGE band is powered on and within range (~10 meters).',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF475569),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
