#include "command_manager.h"

#if USE_WIFI
#include "wifi/wifi_manager.h"
#else
#include "ble/ble_manager.h"
#endif

#include "config.h"
#include "power/power_manager.h"
#include "sensors/sensor_manager.h"
#include "sensors/max30101.h"
#include "../storage/storage_manager.h"

#include "esp_log.h"
#include "esp_system.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#include <algorithm>
#include <cstring>
#include <sys/time.h>

static const char *TAG = "CMD";

CommandManager::CommandManager() {
  collecting = false;
  patientId = 0;
  sampleIntervalMs = DEFAULT_SAMPLE_INTERVAL_MS;
}

void CommandManager::begin() {
  ESP_LOGI(TAG, "Manager Ready");
  ESP_LOGI(TAG, "Sample interval (ms): %lu", (unsigned long)sampleIntervalMs);
}

void CommandManager::processPending(TransportManager &transport, PowerManager &power) {
  if (!transport.hasNewCommand()) {
    return;
  }

  const CommandPacket packet = transport.getCommand();
  const uint8_t rawCommand = static_cast<uint8_t>(packet.command);
  const StatusCode status = executeCommand(packet, power, transport);

  logCommandResult(rawCommand, status);
}

bool CommandManager::isCollecting() const { return collecting; }

uint64_t CommandManager::getPatientId() const { return patientId; }

uint32_t CommandManager::getSampleIntervalMs() const {
  return sampleIntervalMs;
}

StatusCode CommandManager::executeCommand(const CommandPacket &packet,
                                          PowerManager &power,
                                          TransportManager &transport) {
  uint8_t rawCommand = static_cast<uint8_t>(packet.command);

  if (!CommandUtils::isKnownCommand(rawCommand)) {
    return StatusCode::INVALID_COMMAND;
  }

  switch (packet.command) {
  case Command::START_COLLECTION:
    if (collecting) {
      return StatusCode::BUSY;
    }
    collecting = true;
    power.setSensorPower(true); // Turn ON sensor pin
    
    patientId = 0; // Default
    if (packet.length >= sizeof(uint64_t)) {
      memcpy(&patientId, packet.payload, sizeof(uint64_t));
    }
    transport.notifyStatus(collecting, patientId);
    ESP_LOGI(TAG, "Data collection started. Patient ID: %llu", (unsigned long long)patientId);
    return StatusCode::SUCCESS;

  case Command::STOP_COLLECTION:
    if (!collecting) {
      return StatusCode::SUCCESS;
    }
    collecting = false;
    transport.notifyStatus(collecting, patientId);
    MAX30101::powerOff();
    power.setSensorPower(false); // Turn OFF sensor pin
    ESP_LOGI(TAG, "Data collection stopped. PPG sensor turned off.");
    
    ESP_LOGI(TAG, "Automatically syncing collected data...");
    StorageManager::streamData(transport); // Send data to device
    
    return StatusCode::SUCCESS;

  case Command::SYNC_DATA:
    ESP_LOGI(TAG, "SYNC_DATA requested - Streaming to transport");
    if (StorageManager::streamData(transport)) {
        return StatusCode::SUCCESS;
    } else {
        ESP_LOGW(TAG, "SYNC_DATA completed but no data was available to send.");
        return StatusCode::ERROR;
    }

  case Command::GET_STATUS:
    ESP_LOGI(TAG, "Status -> collecting: %s", collecting ? "true" : "false");
    return StatusCode::SUCCESS;

  case Command::GET_BATTERY: {
    ESP_LOGI(TAG, "GET_BATTERY requested - Reading ADC and sending to transport");
    uint8_t battPct = power.getBatteryPercentage();
    transport.notifyBattery(battPct);
    return StatusCode::SUCCESS;
  }

  case Command::GET_LIVE_DATA: {
    ESP_LOGI(TAG, "GET_LIVE_DATA requested - Taking instant reading");
    char jsonBuffer[1024];
    if (SensorManager::takeReading(jsonBuffer, sizeof(jsonBuffer))) {
      size_t len = strlen(jsonBuffer);
      if (len > 0) {
        transport.notifyData((const uint8_t*)jsonBuffer, len);
      }
    }
    logCommandResult(rawCommand, StatusCode::SUCCESS);
    return StatusCode::SUCCESS;
  }

  case Command::SET_TIME: {
    if (packet.length >= 4) {
        uint32_t epoch;
        memcpy(&epoch, packet.payload, sizeof(epoch));
        
        struct timeval tv;
        tv.tv_sec = epoch;
        tv.tv_usec = 0;
        settimeofday(&tv, NULL);
        
        ESP_LOGI(TAG, "System time updated to epoch: %lu", (unsigned long)epoch);
        return StatusCode::SUCCESS;
    }
    return StatusCode::ERROR;
  }

  case Command::RESTART_DEVICE:
    logCommandResult(rawCommand, StatusCode::SUCCESS);
    ESP_LOGI(TAG, "Restart requested");
    fflush(stdout);
    vTaskDelay(pdMS_TO_TICKS(50));
    esp_restart();
    return StatusCode::SUCCESS;

  case Command::SET_SAMPLE_INTERVAL:
    if (packet.length >= 4) {
      uint32_t interval;
      memcpy(&interval, packet.payload, sizeof(interval));
      if (interval >= MIN_SAMPLE_INTERVAL_MS &&
          interval <= MAX_SAMPLE_INTERVAL_MS) {
        sampleIntervalMs = interval;
      } else {
        return StatusCode::ERROR;
      }
    } else {
      sampleIntervalMs = DEFAULT_SAMPLE_INTERVAL_MS;
    }
    ESP_LOGI(TAG, "Sample interval set (ms): %lu",
             (unsigned long)sampleIntervalMs);
    return StatusCode::SUCCESS;

  default:
    return StatusCode::INVALID_COMMAND;
  }
}

void CommandManager::logCommandResult(uint8_t rawCommand,
                                      StatusCode status) const {
  const char *statusStr = "UNKNOWN_STATUS";

  switch (status) {
  case StatusCode::SUCCESS:
    statusStr = "SUCCESS";
    break;
  case StatusCode::ERROR:
    statusStr = "ERROR";
    break;
  case StatusCode::BUSY:
    statusStr = "BUSY";
    break;
  case StatusCode::INVALID_COMMAND:
    statusStr = "INVALID_COMMAND";
    break;
  case StatusCode::BLE_DISCONNECTED:
    statusStr = "TRANSPORT_DISCONNECTED";
    break;
  case StatusCode::NOT_IMPLEMENTED:
    statusStr = "NOT_IMPLEMENTED";
    break;
  default:
    break;
  }

  ESP_LOGI(TAG, "%s (0x%02X) -> %s", CommandUtils::commandToString(rawCommand),
           rawCommand, statusStr);
}
