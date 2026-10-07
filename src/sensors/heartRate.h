/**
 * @file heartRate.h
 * @brief Heart rate calculation algorithm (PBA — Peak Beat Amplitude)
 *
 * Ported from SparkFun MAX3010x Sensor Library.
 * Original by Peter Jansen and Nathan Seidle (SparkFun Electronics).
 * BSD license.
 *
 * Adapted for ESP-IDF (no Arduino dependencies).
 */

#ifndef HEART_RATE_H
#define HEART_RATE_H

#include <stdint.h>
#include <stdbool.h>

/**
 * @brief Checks the given IR sample for a heartbeat using the PBA algorithm.
 * @param sample Raw IR ADC value from the MAX30101.
 * @return true if a beat was detected on this sample.
 */
bool checkForBeat(int32_t sample);

/**
 * @brief DC removal estimator (exponential moving average).
 * @param p Pointer to the accumulator state.
 * @param x New raw sample.
 * @return Estimated DC component.
 */
int32_t averageDCEstimator(int64_t *p, uint32_t x);

/**
 * @brief 16-tap symmetric FIR low-pass filter.
 * @param din AC signal input (sample - DC estimate).
 * @return Filtered output.
 */
int32_t lowPassFIRFilter(int32_t din);

/**
 * @brief 16-bit fixed-point multiply helper.
 */
int64_t mul16(int32_t x, int32_t y);

#endif /* HEART_RATE_H */
