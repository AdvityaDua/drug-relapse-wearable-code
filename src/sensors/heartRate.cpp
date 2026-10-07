/**
 * @file heartRate.cpp
 * @brief Heart rate calculation algorithm (PBA — Peak Beat Amplitude)
 *
 * Ported from SparkFun MAX3010x Sensor Library.
 * Original by Peter Jansen and Nathan Seidle (SparkFun Electronics).
 * BSD license.
 *
 * Adapted for ESP-IDF (no Arduino dependencies).
 */

#include "heartRate.h"

// ---- PBA (Peak Beat Amplitude) Algorithm State ----
static int32_t IR_AC_Max = 20;
static int32_t IR_AC_Min = -20;

static int32_t IR_AC_Signal_Current = 0;
static int32_t IR_AC_Signal_Previous;
static int32_t IR_AC_Signal_min = 0;
static int32_t IR_AC_Signal_max = 0;
static int32_t IR_Average_Estimated;

static int32_t positiveEdge = 0;
static int32_t negativeEdge = 0;
static int64_t ir_avg_reg = 0;

// ---- FIR Filter State ----
static int32_t cbuf[32];
static uint8_t offset = 0;

// FIR coefficients for a 16-tap symmetric low-pass filter
static const uint16_t FIRCoeffs[12] = {172, 321, 579, 927, 1360, 1858, 2390, 2916, 3391, 3768, 4012, 4096};

bool checkForBeat(int32_t sample)
{
    bool beatDetected = false;

    // Save previous AC signal value
    IR_AC_Signal_Previous = IR_AC_Signal_Current;

    // Remove DC component and apply low-pass FIR filter
    IR_Average_Estimated = averageDCEstimator(&ir_avg_reg, sample);
    IR_AC_Signal_Current = lowPassFIRFilter(sample - IR_Average_Estimated);

    // Detect positive zero crossing (rising edge)
    if ((IR_AC_Signal_Previous < 0) && (IR_AC_Signal_Current >= 0))
    {
        IR_AC_Max = IR_AC_Signal_max;
        IR_AC_Min = IR_AC_Signal_min;

        positiveEdge = 1;
        negativeEdge = 0;
        IR_AC_Signal_max = 0;

        // Check if the amplitude of the AC signal is large enough to be a valid beat
        if ((IR_AC_Max - IR_AC_Min) > 20 && (IR_AC_Max - IR_AC_Min) < 1000)
        {
            beatDetected = true;
        }
    }

    // Detect negative zero crossing (falling edge)
    if ((IR_AC_Signal_Previous > 0) && (IR_AC_Signal_Current <= 0))
    {
        positiveEdge = 0;
        negativeEdge = 1;
        IR_AC_Signal_min = 0;
    }

    // Track the maximum of the positive half-wave
    if (positiveEdge && (IR_AC_Signal_Current > IR_AC_Signal_Previous))
    {
        IR_AC_Signal_max = IR_AC_Signal_Current;
    }

    // Track the minimum of the negative half-wave
    if (negativeEdge && (IR_AC_Signal_Current < IR_AC_Signal_Previous))
    {
        IR_AC_Signal_min = IR_AC_Signal_Current;
    }

    return beatDetected;
}

int32_t averageDCEstimator(int64_t *p, uint32_t x)
{
    *p += ((((int64_t)x << 15) - *p) >> 4);
    return (*p >> 15);
}

int32_t lowPassFIRFilter(int32_t din)
{
    cbuf[offset] = din;

    int64_t z = mul16(FIRCoeffs[11], cbuf[(offset - 11) & 0x1F]);

    for (uint8_t i = 0; i < 11; i++)
    {
        z += mul16(FIRCoeffs[i], cbuf[(offset - i) & 0x1F] + cbuf[(offset - 22 + i) & 0x1F]);
    }

    offset++;
    offset %= 32;

    return (z >> 15);
}

int64_t mul16(int32_t x, int32_t y)
{
    return ((int64_t)x * (int64_t)y);
}
