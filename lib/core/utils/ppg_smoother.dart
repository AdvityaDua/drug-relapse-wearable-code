/// A utility that passes PPG sensor values (HR, SpO2) through from the hardware.
/// Null values fall back to the last known value; non-null values are returned as-is.
class PpgSmoother {
  num? _previousHR;
  num? _previousSPO2;

  /// Resets the baselines. Useful when starting a new sync session or connecting.
  void reset() {
    _previousHR = null;
    _previousSPO2 = null;
  }

  /// Returns the original Heart Rate (HR) value received from the sensor.
  /// Falls back to the last known value if [currentHR] is null.
  num? smoothHR(num? currentHR) {
    if (currentHR == null) return _previousHR;

    // Update baseline and return the raw sensor value directly.
    _previousHR = currentHR;
    return currentHR;
  }

  /// Returns the original Blood Oxygen (SpO2) value received from the sensor.
  /// Falls back to the last known value if [currentSPO2] is null.
  num? smoothSPO2(num? currentSPO2) {
    if (currentSPO2 == null) return _previousSPO2;

    // Update baseline and return the raw sensor value directly.
    _previousSPO2 = currentSPO2;
    return currentSPO2;
  }
}
