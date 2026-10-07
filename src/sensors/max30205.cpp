#include "max30205.h"
#include "driver/i2c.h"
#include "config.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

// Set to 0x48 to avoid conflict with TinyGSR at 0x49
// MAX30205 has configurable address via A0, A1, A2 pins.
// Base address is 0x48, possible range: 0x48 - 0x4F.
// We auto-detect since the pin config varies per board.
#define MAX30205_ADDR_BASE 0x48
#define MAX30205_ADDR_END  0x4F

static const char* TAG = "MAX30205";
static uint8_t deviceAddr = 0; // 0 = not found

#define REG_TEMPERATURE   0x00
#define REG_CONFIGURATION 0x01

#define RESOLUTION        0.00390625f

namespace MAX30205
{
    static esp_err_t write_reg(uint8_t reg, uint8_t data) {
        uint8_t write_buf[2] = {reg, data};
        return i2c_master_write_to_device((i2c_port_t)I2C_MASTER_NUM, deviceAddr, write_buf, 2, pdMS_TO_TICKS(100));
    }

    static esp_err_t read_reg(uint8_t reg, uint8_t *data) {
        return i2c_master_write_read_device((i2c_port_t)I2C_MASTER_NUM, deviceAddr, &reg, 1, data, 1, pdMS_TO_TICKS(100));
    }

    static esp_err_t read_len(uint8_t reg, uint8_t *data, size_t len) {
        return i2c_master_write_read_device((i2c_port_t)I2C_MASTER_NUM, deviceAddr, &reg, 1, data, len, pdMS_TO_TICKS(100));
    }

    bool init() {
        deviceAddr = MAX30205_ADDR_BASE; // 0x48 — confirmed by bus scan

        // The MAX30205 can be finicky after other sensors have been initialized
        // on the same I2C bus. Retry a few times with delays.
        uint8_t config = 0;
        bool found = false;
        for (int attempt = 0; attempt < 5; attempt++) {
            if (attempt > 0) {
                vTaskDelay(pdMS_TO_TICKS(20)); // Give the bus time to settle
            }
            if (read_reg(REG_CONFIGURATION, &config) == ESP_OK) {
                found = true;
                ESP_LOGI(TAG, "MAX30205 found at 0x%02X (attempt %d)", deviceAddr, attempt + 1);
                break;
            }
        }

        if (!found) {
            // Try all other possible addresses as fallback
            for (uint8_t addr = MAX30205_ADDR_BASE; addr <= MAX30205_ADDR_END; addr++) {
                if (addr == 0x49) continue; // Skip TLA2022
                if (addr == deviceAddr) continue; // Already tried
                
                uint8_t reg = REG_CONFIGURATION;
                uint8_t val = 0;
                if (i2c_master_write_read_device(
                        (i2c_port_t)I2C_MASTER_NUM, addr, &reg, 1, &val, 1, pdMS_TO_TICKS(100)) == ESP_OK) {
                    deviceAddr = addr;
                    config = val;
                    found = true;
                    ESP_LOGI(TAG, "MAX30205 found at alternate address 0x%02X", addr);
                    break;
                }
            }
        }

        if (!found) {
            ESP_LOGE(TAG, "MAX30205 not found at any address (0x48-0x4F)!");
            deviceAddr = 0;
            return false;
        }

        // Put the sensor into CONTINUOUS mode (shutdown bit = 0)
        // This way it always has a fresh temperature ready to read.
        // One-shot mode was unreliable on this shared I2C bus.
        write_reg(REG_CONFIGURATION, config & ~0x01);
        
        // Wait for first conversion to complete (~50ms)
        vTaskDelay(pdMS_TO_TICKS(60));
        
        return true;
    }

    float readTemperature() {
        if (deviceAddr == 0) {
            return -999.0f; // Not initialized
        }

        // In continuous mode, just read the temperature register directly.
        // Retry up to 3 times if the I2C read fails.
        uint8_t raw[2] = {0};
        bool success = false;
        for (int attempt = 0; attempt < 3; attempt++) {
            if (read_len(REG_TEMPERATURE, raw, 2) == ESP_OK) {
                success = true;
                break;
            }
            vTaskDelay(pdMS_TO_TICKS(5));
        }

        if (!success) {
            ESP_LOGE(TAG, "Failed to read temperature after 3 attempts");
            return -999.0f;
        }

        // 16-bit signed, MSB first
        int16_t value = (int16_t)((raw[0] << 8) | raw[1]);
        float temp = value * RESOLUTION;

        // Sanity check: log suspicious values for debugging
        if (temp < 5.0f || temp > 60.0f) {
            ESP_LOGW(TAG, "Suspicious reading: raw=0x%02X%02X -> %.4f C", raw[0], raw[1], temp);
        }

        return temp;
    }
}
