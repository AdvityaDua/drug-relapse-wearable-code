/**
 * @file max30101.h
 * @brief MAX30101 Pulse Oximeter & Heart Rate Sensor Driver
 *
 * Ported from SparkFun MAX3010x Sensor Library for ESP-IDF.
 * Uses native ESP-IDF I2C APIs (no Arduino/Wire dependencies).
 *
 * Configured for SmartFlex MAX30101 breakout board.
 * I2C Address: 0x57  |  Part ID: 0x15
 */

#pragma once

#include <stdint.h>
#include <stdbool.h>

// ----- I2C Address -----
#define MAX30101_I2C_ADDR       0x57

// ----- Register Addresses (from MAX30101 datasheet & SparkFun library) -----

// Status Registers
#define MAX30101_INTSTAT1       0x00
#define MAX30101_INTSTAT2       0x01
#define MAX30101_INTENABLE1     0x02
#define MAX30101_INTENABLE2     0x03

// FIFO Registers
#define MAX30101_FIFOWRITEPTR   0x04
#define MAX30101_FIFOOVERFLOW   0x05
#define MAX30101_FIFOREADPTR    0x06
#define MAX30101_FIFODATA       0x07

// Configuration Registers
#define MAX30101_FIFOCONFIG     0x08
#define MAX30101_MODECONFIG     0x09
#define MAX30101_SPO2CONFIG     0x0A    // Also called "Particle Config" in SparkFun lib

// LED Pulse Amplitude Registers
#define MAX30101_LED1_PA        0x0C    // Red LED
#define MAX30101_LED2_PA        0x0D    // IR LED
#define MAX30101_LED3_PA        0x0E    // Green LED (MAX30105 only, not on MAX30101/02)
#define MAX30101_LED_PROX_AMP   0x10    // Proximity mode LED pulse amplitude

// Multi-LED Mode Control Registers
#define MAX30101_MULTILEDCTRL1  0x11    // Slot 2 [6:4] | Slot 1 [2:0]
#define MAX30101_MULTILEDCTRL2  0x12    // Slot 4 [6:4] | Slot 3 [2:0]

// Die Temperature Registers
#define MAX30101_DIETEMPINT     0x1F
#define MAX30101_DIETEMPFRAC    0x20
#define MAX30101_DIETEMPCONFIG  0x21

// Part ID Registers
#define MAX30101_REVISIONID     0xFE
#define MAX30101_PARTID         0xFF    // Should return 0x15

// ----- Configuration Constants (SparkFun naming convention) -----

// FIFO Configuration (register 0x08)
#define MAX30101_SAMPLEAVG_1    0x00
#define MAX30101_SAMPLEAVG_2    0x20
#define MAX30101_SAMPLEAVG_4    0x40
#define MAX30101_SAMPLEAVG_8    0x60
#define MAX30101_SAMPLEAVG_16   0x80
#define MAX30101_SAMPLEAVG_32   0xA0
#define MAX30101_ROLLOVER_EN    0x10
#define MAX30101_ROLLOVER_DIS   0x00

// Mode Configuration (register 0x09)
#define MAX30101_MODE_REDONLY   0x02    // Heart Rate mode (Red LED only)
#define MAX30101_MODE_REDIRONLY 0x03    // SpO2 mode (Red + IR LEDs)
#define MAX30101_MODE_MULTILED  0x07    // Multi-LED mode (configurable slots)
#define MAX30101_SHUTDOWN       0x80
#define MAX30101_RESET          0x40

// SpO2 Configuration (register 0x0A)
// ADC Range
#define MAX30101_ADCRANGE_2048  0x00
#define MAX30101_ADCRANGE_4096  0x20
#define MAX30101_ADCRANGE_8192  0x40
#define MAX30101_ADCRANGE_16384 0x60
// Sample Rate
#define MAX30101_SAMPLERATE_50  0x00
#define MAX30101_SAMPLERATE_100 0x04
#define MAX30101_SAMPLERATE_200 0x08
#define MAX30101_SAMPLERATE_400 0x0C
#define MAX30101_SAMPLERATE_800 0x10
#define MAX30101_SAMPLERATE_1000 0x14
#define MAX30101_SAMPLERATE_1600 0x18
#define MAX30101_SAMPLERATE_3200 0x1C
// Pulse Width
#define MAX30101_PULSEWIDTH_69  0x00    // 15-bit resolution
#define MAX30101_PULSEWIDTH_118 0x01    // 16-bit resolution
#define MAX30101_PULSEWIDTH_215 0x02    // 17-bit resolution
#define MAX30101_PULSEWIDTH_411 0x03    // 18-bit resolution

// Bitmasks for read-modify-write operations
#define MAX30101_SAMPLEAVG_MASK     0x1F    // bits [7:5]
#define MAX30101_ROLLOVER_MASK      0xEF    // bit [4]
#define MAX30101_MODE_MASK          0xF8    // bits [2:0]
#define MAX30101_ADCRANGE_MASK      0x9F    // bits [6:5]
#define MAX30101_SAMPLERATE_MASK    0xE3    // bits [4:2]
#define MAX30101_PULSEWIDTH_MASK    0xFC    // bits [1:0]
#define MAX30101_SHUTDOWN_MASK      0x7F    // bit [7]
#define MAX30101_RESET_MASK         0xBF    // bit [6]

// Multi-LED Slot Configuration (register 0x11, 0x12)
#define MAX30101_SLOT_NONE          0x00
#define MAX30101_SLOT_RED           0x01
#define MAX30101_SLOT_IR            0x02
#define MAX30101_SLOT_GREEN         0x03
#define MAX30101_SLOT1_MASK         0xF8    // bits [2:0] of reg 0x11
#define MAX30101_SLOT2_MASK         0x8F    // bits [6:4] of reg 0x11
#define MAX30101_SLOT3_MASK         0xF8    // bits [2:0] of reg 0x12
#define MAX30101_SLOT4_MASK         0x8F    // bits [6:4] of reg 0x12

// Expected Part ID
#define MAX30101_EXPECTED_PARTID    0x15

namespace MAX30101
{
    struct MAX30101_Data {
        uint32_t red;
        uint32_t ir;
        uint32_t green;
        int32_t heartRate;
        int8_t validHR;
        int32_t spo2;
        int8_t validSPO2;
    };

    /**
     * @brief Resets and configures the MAX30101 sensor.
     *
     * Performs soft reset, verifies Part ID (0x15), and configures
     * for SpO2 mode (Red + IR) at 100Hz/4 averaging = 25Hz effective,
     * with 411µs pulse width and moderate LED current.
     *
     * @return true if initialization was successful.
     */
    bool init();

    /**
     * @brief Powers off the MAX30101 by setting the SHDN bit.
     */
    void powerOff();

    /**
     * @brief Reads available FIFO samples, runs PBA beat detection
     *        on IR channel, and returns computed HR data.
     *
     * Should be called periodically (e.g., every 1 second).
     * The function reads all available FIFO samples since the last call,
     * runs SparkFun's checkForBeat() on each IR sample, and computes
     * a 4-beat moving average BPM.
     *
     * @return MAX30101_Data with raw values and computed HR.
     *         spo2 is always -999 (disabled for wrist reflective mode).
     */
    MAX30101_Data readAndCalculate();
}
