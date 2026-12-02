import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

class Environment {
  // Set to true to enable frontend UI testing without the backend
  static const bool useMockMode = false;

  // Use local IP for physical devices to connect to laptop
  static String get baseUrl {
    return 'https://backend.wearable.advitya-dua.dev/api';
  }
}
