import 'package:flutter_blue_plus/flutter_blue_plus.dart';

void main() {
  var device = BluetoothDevice(remoteId: DeviceIdentifier('11:22:33:44:55:66'));
  device.connect();
}
