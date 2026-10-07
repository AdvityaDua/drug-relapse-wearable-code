/**
 * @file max30101.cpp
 * @brief MAX30101 Pulse Oximeter & Heart Rate Sensor Driver
 *
 * Ported from SparkFun MAX3010x Sensor Library for ESP-IDF.
 * Uses native ESP-IDF I2C APIs.
 *
 * Key differences from the SparkFun Arduino library:
 *   - Uses i2c_master_write_to_device / i2c_master_write_read_device
 *     instead of Wire.h
 *   - No class wrapping — uses a namespace to match the rest of this project
 *   - bitMask() helper for safe read-modify-write of configuration registers
 *
 * Configured for SmartFlex MAX30101 breakout board in SpO2 mode (Red + IR).
 */

#include "max30101.h"
#include "heartRate.h"
#include "config.h"
#include "driver/i2c.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include <string.h>
#include <cmath>

static const char *TAG = "MAX30101";

// ---------------------------------------------------------
// Daniel Wiese Filters
// ---------------------------------------------------------
class HighPassFilter {
    float alpha, last_val, last_out;
public:
    HighPassFilter(float cutoff, float freq) {
        alpha = 1.0f / (1.0f + 1.0f / (2.0f * 3.14159f * cutoff * (1.0f / freq)));
        last_val = NAN; last_out = 0;
    }
    float process(float val) {
        if (std::isnan(last_val)) { last_val = val; last_out = 0; return 0; }
        last_out = alpha * (last_out + val - last_val);
        last_val = val; return last_out;
    }
    void reset() { last_val = NAN; }
};

class LowPassFilter {
    float alpha, last_out;
public:
    LowPassFilter(float cutoff, float freq) {
        alpha = 2.0f * 3.14159f * cutoff * (1.0f / freq) / (2.0f * 3.14159f * cutoff * (1.0f / freq) + 1.0f);
        last_out = NAN;
    }
    float process(float val) {
        if (std::isnan(last_out)) { last_out = val; return val; }
        last_out = last_out + alpha * (val - last_out); return last_out;
    }
    void reset() { last_out = NAN; }
};

class Differentiator {
    float last_val = NAN;
public:
    Differentiator(float freq) {}
    float process(float val) {
        if (std::isnan(last_val)) { last_val = val; return 0; }
        float diff = val - last_val;
        last_val = val; return diff;
    }
    void reset() { last_val = NAN; }
};

template<int N>
class MovingAverageFilter {
    int samples[N];
    int count_v = 0;
    int head = 0;
public:
    int process(int val) {
        samples[head] = val;
        head = (head + 1) % N;
        if (count_v < N) count_v++;
        long sum = 0;
        for (int i = 0; i < count_v; i++) sum += samples[i];
        return sum / count_v;
    }
    int count() { return count_v; }
    void reset() { count_v = 0; head = 0; }
};

namespace MAX30101
{
    // =========================================================================
    // I2C Low-Level Helpers
    // =========================================================================

    /**
     * @brief Write a single byte to a register.
     */
    static esp_err_t writeReg(uint8_t reg, uint8_t value)
    {
        uint8_t buf[2] = {reg, value};
        return i2c_master_write_to_device(
            (i2c_port_t)I2C_MASTER_NUM, MAX30101_I2C_ADDR,
            buf, 2, pdMS_TO_TICKS(I2C_MASTER_TIMEOUT_MS));
    }

    /**
     * @brief Read one or more bytes starting from a register.
     */
    static esp_err_t readReg(uint8_t reg, uint8_t *data, size_t len)
    {
        return i2c_master_write_read_device(
            (i2c_port_t)I2C_MASTER_NUM, MAX30101_I2C_ADDR,
            &reg, 1, data, len, pdMS_TO_TICKS(I2C_MASTER_TIMEOUT_MS));
    }

    /**
     * @brief Read a single register and return its value.
     *        Returns 0 on I2C failure.
     */
    static uint8_t readRegSingle(uint8_t reg)
    {
        uint8_t val = 0;
        readReg(reg, &val, 1);
        return val;
    }

    /**
     * @brief Read-modify-write a register.
     *
     * Reads the current value, clears the bits specified by `mask`,
     * then ORs in `value`. This is SparkFun's bitMask() pattern.
     *
     * @param reg    Register address.
     * @param mask   Bits to KEEP (1 = keep, 0 = clear).
     * @param value  New value to OR into the cleared bits.
     */
    static void bitMask(uint8_t reg, uint8_t mask, uint8_t value)
    {
        uint8_t original = readRegSingle(reg);
        original = (original & mask) | value;
        writeReg(reg, original);
    }

    // =========================================================================
    // Configuration Helpers (mirrors SparkFun's public API)
    // =========================================================================

    static void softReset()
    {
        bitMask(MAX30101_MODECONFIG, MAX30101_RESET_MASK, MAX30101_RESET);

        // Wait for reset to complete (RESET bit auto-clears)
        uint32_t startTime = xTaskGetTickCount();
        while (true)
        {
            uint8_t response = readRegSingle(MAX30101_MODECONFIG);
            if ((response & MAX30101_RESET) == 0)
                break;
            if ((xTaskGetTickCount() - startTime) > pdMS_TO_TICKS(100))
            {
                ESP_LOGW(TAG, "Soft reset timeout — continuing anyway");
                break;
            }
            vTaskDelay(pdMS_TO_TICKS(1));
        }
    }

    static void setFIFOAverage(uint8_t avg)
    {
        bitMask(MAX30101_FIFOCONFIG, MAX30101_SAMPLEAVG_MASK, avg);
    }

    static void enableFIFORollover()
    {
        bitMask(MAX30101_FIFOCONFIG, MAX30101_ROLLOVER_MASK, MAX30101_ROLLOVER_EN);
    }

    static void setLEDMode(uint8_t mode)
    {
        bitMask(MAX30101_MODECONFIG, MAX30101_MODE_MASK, mode);
    }

    static void setADCRange(uint8_t range)
    {
        bitMask(MAX30101_SPO2CONFIG, MAX30101_ADCRANGE_MASK, range);
    }

    static void setSampleRate(uint8_t rate)
    {
        bitMask(MAX30101_SPO2CONFIG, MAX30101_SAMPLERATE_MASK, rate);
    }

    static void setPulseWidth(uint8_t width)
    {
        bitMask(MAX30101_SPO2CONFIG, MAX30101_PULSEWIDTH_MASK, width);
    }

    static void setPulseAmplitudeRed(uint8_t value)
    {
        writeReg(MAX30101_LED1_PA, value);
    }

    static void setPulseAmplitudeIR(uint8_t value)
    {
        writeReg(MAX30101_LED2_PA, value);
    }

    static void setPulseAmplitudeGreen(uint8_t value)
    {
        writeReg(MAX30101_LED3_PA, value);
    }

    /**
     * @brief Configure Multi-LED mode slots.
     * In Multi-LED mode, each slot can be assigned to a LED channel.
     * The number of active slots determines bytes per FIFO sample (3 bytes per slot).
     */
    static void enableSlot(uint8_t slotNumber, uint8_t device)
    {
        switch (slotNumber)
        {
        case 1:
            bitMask(MAX30101_MULTILEDCTRL1, MAX30101_SLOT1_MASK, device);
            break;
        case 2:
            bitMask(MAX30101_MULTILEDCTRL1, MAX30101_SLOT2_MASK, device << 4);
            break;
        case 3:
            bitMask(MAX30101_MULTILEDCTRL2, MAX30101_SLOT3_MASK, device);
            break;
        case 4:
            bitMask(MAX30101_MULTILEDCTRL2, MAX30101_SLOT4_MASK, device << 4);
            break;
        default:
            break;
        }
    }

    static void disableAllSlots()
    {
        writeReg(MAX30101_MULTILEDCTRL1, 0);
        writeReg(MAX30101_MULTILEDCTRL2, 0);
    }

    static void clearFIFO()
    {
        writeReg(MAX30101_FIFOWRITEPTR, 0);
        writeReg(MAX30101_FIFOOVERFLOW, 0);
        writeReg(MAX30101_FIFOREADPTR, 0);
    }

    // =========================================================================
    // Public API
    // =========================================================================

    // Beat detection state
    static int32_t sampleCounter = 0;
    static int beatAvg = 0;

    // Minimum Green signal threshold for finger/wrist presence detection.
    static const uint32_t GREEN_FINGER_THRESHOLD = 3000;

    // Daniel Wiese Algorithm State (Adjusted for 25Hz effective sample rate)
    HighPassFilter high_pass_filter(0.5, 25.0);
    LowPassFilter low_pass_filter(5.0, 25.0);
    Differentiator differentiator(25.0);
    MovingAverageFilter<10> averager;

    long last_heartbeat = 0;
    float last_diff = NAN;
    bool crossed = false;
    long crossed_time = 0;

    bool init()
    {
        ESP_LOGI(TAG, "Initializing MAX30101 (SmartFlex breakout) at I2C 0x%02X...", MAX30101_I2C_ADDR);

        // --------------------------------------------------
        // Step 1: Soft Reset
        // --------------------------------------------------
        softReset();
        ESP_LOGI(TAG, "  Soft reset complete.");

        // --------------------------------------------------
        // Step 2: Verify Part ID
        // --------------------------------------------------
        uint8_t partId = readRegSingle(MAX30101_PARTID);
        ESP_LOGI(TAG, "  Part ID: 0x%02X (expected 0x%02X)", partId, MAX30101_EXPECTED_PARTID);

        if (partId != MAX30101_EXPECTED_PARTID)
        {
            ESP_LOGE(TAG, "  Part ID mismatch! Check wiring and power.");
            return false;
        }

        uint8_t revId = readRegSingle(MAX30101_REVISIONID);
        ESP_LOGI(TAG, "  Revision ID: 0x%02X", revId);

        // --------------------------------------------------
        // Step 3: Configure FIFO
        // --------------------------------------------------
        // Sample averaging = 4 → 100 Hz / 4 = 25 Hz effective
        // We MUST use 25Hz because the main loop polls every 1 second, 
        // and the FIFO can only hold 32 samples. 400Hz would overflow it.
        setFIFOAverage(MAX30101_SAMPLEAVG_4);
        enableFIFORollover();

        // --------------------------------------------------
        // Step 4: Configure LED Mode → Multi-LED (for Green LED)
        // --------------------------------------------------
        setLEDMode(MAX30101_MODE_MULTILED);

        // --------------------------------------------------
        // Step 5: Configure ADC
        // --------------------------------------------------
        setADCRange(MAX30101_ADCRANGE_4096);
        setSampleRate(MAX30101_SAMPLERATE_100);
        setPulseWidth(MAX30101_PULSEWIDTH_411);

        // --------------------------------------------------
        // Step 6: Set LED Pulse Amplitudes
        // --------------------------------------------------
        // Green LED at 0xFF (~50 mA) — maximum power for wrist reflective PPG
        // Red and IR turned off (not needed for wrist HR, saves battery)
        setPulseAmplitudeRed(0x00);
        setPulseAmplitudeIR(0x00);
        setPulseAmplitudeGreen(0xFF);

        // --------------------------------------------------
        // Step 7: Configure Multi-LED Slots
        // --------------------------------------------------
        // Only Slot 1 = Green — single channel, 3 bytes per FIFO sample
        disableAllSlots();
        enableSlot(1, MAX30101_SLOT_GREEN);

        // --------------------------------------------------
        // Step 8: Clear FIFO
        // --------------------------------------------------
        clearFIFO();

        // Reset beat detection state
        sampleCounter = 0;
        beatAvg = 0;

        // Reset Daniel Wiese filter state
        high_pass_filter.reset();
        low_pass_filter.reset();
        differentiator.reset();
        averager.reset();
        last_diff = NAN;
        last_heartbeat = 0;
        crossed = false;
        crossed_time = 0;

        ESP_LOGI(TAG, "MAX30101 initialized successfully.");
        ESP_LOGI(TAG, "  Mode: Multi-LED (Green only — wrist PPG)");
        ESP_LOGI(TAG, "  ADC Range: 4096 nA");
        ESP_LOGI(TAG, "  Sample Rate: 100 Hz (25 Hz effective with 4x avg)");
        ESP_LOGI(TAG, "  Pulse Width: 411 µs (18-bit)");
        ESP_LOGI(TAG, "  LED Current: Green=0xFF (~50 mA MAX), Red=OFF, IR=OFF");

        // Debug: Read back key registers to verify config
        ESP_LOGI(TAG, "  [REG VERIFY] FIFO_CONFIG(0x08)=0x%02X  MODE(0x09)=0x%02X  SPO2(0x0A)=0x%02X",
                 readRegSingle(MAX30101_FIFOCONFIG), readRegSingle(MAX30101_MODECONFIG), readRegSingle(MAX30101_SPO2CONFIG));
        ESP_LOGI(TAG, "  [REG VERIFY] LED1_PA(0x0C)=0x%02X  LED2_PA(0x0D)=0x%02X  LED3_PA(0x0E)=0x%02X",
                 readRegSingle(MAX30101_LED1_PA), readRegSingle(MAX30101_LED2_PA), readRegSingle(MAX30101_LED3_PA));
        ESP_LOGI(TAG, "  [REG VERIFY] SLOT_CTRL1(0x11)=0x%02X  SLOT_CTRL2(0x12)=0x%02X",
                 readRegSingle(MAX30101_MULTILEDCTRL1), readRegSingle(MAX30101_MULTILEDCTRL2));

        return true;
    }

    void powerOff()
    {
        bitMask(MAX30101_MODECONFIG, MAX30101_SHUTDOWN_MASK, MAX30101_SHUTDOWN);
        ESP_LOGI(TAG, "MAX30101 powered off (SHDN bit set).");
    }



    MAX30101_Data readAndCalculate()
    {
        MAX30101_Data outData = {0, 0, 0, 0, 0, -999, 0};

        uint8_t wrPtr = 0, rdPtr = 0;
        if (readReg(MAX30101_FIFOWRITEPTR, &wrPtr, 1) != ESP_OK ||
            readReg(MAX30101_FIFOREADPTR, &rdPtr, 1) != ESP_OK)
        {
            return outData;
        }

        int samplesAvailable = (int)wrPtr - (int)rdPtr;
        if (samplesAvailable < 0) samplesAvailable += 32;

        if (samplesAvailable == 0)
        {
            outData.heartRate = beatAvg;
            outData.validHR = (beatAvg > 0) ? 1 : 0;
            return outData;
        }

        uint32_t sumGreen = 0;
        int samplesRead = 0;

        for (int i = 0; i < samplesAvailable; i++)
        {
            uint8_t fifoData[3] = {0};
            if (readReg(MAX30101_FIFODATA, fifoData, 3) != ESP_OK) continue;

            uint32_t green = ((uint32_t)(fifoData[0] & 0x03) << 16) |
                             ((uint32_t)fifoData[1] << 8) |
                             (uint32_t)fifoData[2];

            sumGreen += green;
            samplesRead++;
            sampleCounter++; // Keep track of total samples

            if (green > GREEN_FINGER_THRESHOLD)
            {
                float current_value = (float)green;
                current_value = low_pass_filter.process(current_value);
                current_value = high_pass_filter.process(current_value);
                float current_diff = differentiator.process(current_value);

                if(!std::isnan(current_diff) && !std::isnan(last_diff)) {
                    if(last_diff > 0 && current_diff < 0) {
                        crossed = true;
                        crossed_time = sampleCounter * 40; // 40ms per sample at 25Hz
                    }
                    if(current_diff > 0) {
                        crossed = false;
                    }

                    if(crossed && current_diff < -100.0) { // Using a more permissive threshold for 25Hz
                        long now = sampleCounter * 40; // Simulated timestamp
                        if(last_heartbeat != 0 && now - last_heartbeat > 300) {
                            int bpm = 60000 / (now - last_heartbeat);
                            if(bpm > 40 && bpm < 250) {
                                beatAvg = averager.process(bpm);
                            }
                        }
                        crossed = false;
                        last_heartbeat = now;
                    }
                }
                last_diff = current_diff;
            }
            else
            {
                differentiator.reset();
                averager.reset();
                low_pass_filter.reset();
                high_pass_filter.reset();
                beatAvg = 0;
                last_heartbeat = 0;
            }
        }

        uint32_t avgGreen = (samplesRead > 0) ? (sumGreen / samplesRead) : 0;
        outData.red = 0;
        outData.ir = 0;
        outData.green = avgGreen;

        if (avgGreen < GREEN_FINGER_THRESHOLD)
        {
            outData.heartRate = 0;
            outData.validHR = 0;
            ESP_LOGI(TAG, "FIFO: %d samples | Green Avg: %lu | No finger/wrist detected", samplesRead, avgGreen);
        }
        else
        {
            outData.heartRate = beatAvg;
            outData.validHR = (beatAvg > 0) ? 1 : 0;
            ESP_LOGI(TAG, "FIFO: %d samples | Green Avg: %lu | HR: %ld bpm (valid: %s)",
                     samplesRead, avgGreen, (long)outData.heartRate, outData.validHR ? "YES" : "NO");
        }

        outData.spo2 = -999;
        outData.validSPO2 = 0;

        return outData;
    }
}
