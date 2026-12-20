#include <Arduino.h>
#include <ArduinoJson.h>
#include <LittleFS.h>
#include <WebServer.h>
#include <WiFi.h>
#include <WiFiManager.h>
#include <esp_system.h>
#include <time.h>

#include "configuration.h"
#include "indicator.h"
#include "simulator.h"

namespace {
constexpr size_t maxBodyBytes = 16384;
constexpr size_t jsonCapacity = 49152;
constexpr uint32_t setupHoldMs = 3000;
constexpr uint32_t portalDurationMs = 300000;
constexpr uint8_t indicatorPin = 2;

WebServer server(80);
WiFiManager wifiManager;
fs::LittleFSFS configFilesystem;
Simulator simulator;
Indicator indicator;
String savedSchedule;
String savedConfig;
bool storageReady = false;
bool websiteReady = false;
bool apiRunning = false;
bool portalActive = false;
bool buttonHandled = false;
uint32_t buttonSince = 0;
uint32_t portalSince = 0;
uint32_t lastMillis = 0;
uint64_t elapsedMillis = 0;
wl_status_t lastWifiStatus = WL_IDLE_STATUS;

uint64_t nowMillis() {
  uint32_t current = millis();
  elapsedMillis += static_cast<uint32_t>(current - lastMillis);
  lastMillis = current;
  return elapsedMillis;
}

void respond(int code, JsonDocument& json) {
  String body;
  serializeJson(json, body);
  server.send(code, "application/json", body);
}

void errorResponse(int code, const char* message) {
  StaticJsonDocument<256> result;
  result["ok"] = false;
  result["error"] = message;
  respond(code, result);
}

bool readBody(DynamicJsonDocument& json) {
  String body = server.arg("plain");
  if (body.length() == 0 || body.length() > maxBodyBytes) {
    errorResponse(400, "A JSON body of at most 16384 bytes is required.");
    return false;
  }
  DeserializationError error = deserializeJson(json, body);
  if (error) {
    errorResponse(400, "Invalid or oversized JSON document.");
    return false;
  }
  return true;
}

bool applyConfiguration(JsonVariantConst config, Simulator& candidate, String& schedule) {
  DynamicJsonDocument device(jsonCapacity);
  makeDeviceSchedule(config, device);
  std::string error;
  if (!candidate.setSchedule(device.as<JsonVariantConst>(), error)) {
    Serial.printf("ERROR: Configuration rejected: %s\n", error.c_str());
    return false;
  }
  serializeJson(device, schedule);
  return true;
}

void putConfiguration() {
  indicator.commandReceived(millis());
  DynamicJsonDocument json(jsonCapacity);
  if (!readBody(json)) return;
  Simulator candidate = simulator;
  String schedule;
  if (!applyConfiguration(json.as<JsonVariantConst>(), candidate, schedule)) {
    errorResponse(400, "Configuration could not be applied.");
    return;
  }
  if (!storageReady) {
    errorResponse(500, "Configuration storage is unavailable.");
    return;
  }
  String config;
  serializeJson(json, config);
  // TODO: Preserve the previous file if power fails during a configuration write.
  File file = configFilesystem.open("/config.json", "w");
  if (!file || file.print(config) != config.length()) {
    errorResponse(500, "Could not save configuration.");
    return;
  }
  file.close();
  savedConfig = config;
  savedSchedule = schedule;
  simulator = candidate;
  configTzTime(json["timezone"].as<const char*>(), "pool.ntp.org", "time.nist.gov");
  StaticJsonDocument<64> result;
  result["ok"] = true;
  respond(200, result);
}

void getConfiguration() {
  if (savedConfig.isEmpty()) {
    errorResponse(404, "Import the existing configuration first.");
    return;
  }
  server.send(200, "application/json", savedConfig);
}

void getSchedule() {
  if (savedSchedule.isEmpty()) {
    errorResponse(404, "No schedule stored.");
    return;
  }
  server.send(200, "application/json", savedSchedule);
}

void getStatus() {
  DynamicJsonDocument result(4096);
  simulator.status(result.to<JsonObject>(), nowMillis());
  result["online"] = true;
  time_t raw = time(nullptr);
  if (raw >= 1577836800) {
    struct tm local;
    char date[32], offset[8], iso[40];
    localtime_r(&raw, &local);
    strftime(date, sizeof(date), "%Y-%m-%dT%H:%M:%S", &local);
    strftime(offset, sizeof(offset), "%z", &local);
    snprintf(iso, sizeof(iso), "%s%.3s:%.2s", date, offset, offset + 3);
    result["time"] = iso;
  } else {
    result["time"] = nullptr;
  }
  respond(200, result);
}

void run() {
  indicator.commandReceived(millis());
  digitalWrite(indicatorPin, LOW);
  DynamicJsonDocument json(jsonCapacity);
  if (!readBody(json)) return;
  std::string error;
  if (!simulator.run(json.as<JsonVariantConst>(), nowMillis(), error)) {
    errorResponse(400, error.c_str());
    return;
  }
  StaticJsonDocument<64> result;
  result["ok"] = true;
  respond(200, result);
}

void action(bool skip) {
  indicator.commandReceived(millis());
  digitalWrite(indicatorPin, LOW);
  if (skip) simulator.skip(nowMillis());
  else simulator.stop();
  StaticJsonDocument<64> result;
  result["ok"] = true;
  respond(200, result);
}

void startPortal() {
  if (portalActive) return;
  if (apiRunning) {
    server.stop();
    apiRunning = false;
  }
  WiFi.disconnect(false, false);
  char name[32], password[17];
  uint64_t mac = ESP.getEfuseMac();
  snprintf(name, sizeof(name), "Irrigation-Setup-%04X", static_cast<unsigned>(mac & 0xffff));
  snprintf(password, sizeof(password), "%08X%08X",
           static_cast<unsigned>(esp_random()), static_cast<unsigned>(esp_random()));
  Serial.printf("\nWi-Fi setup network: %s\nTemporary Wi-Fi password: %s\n", name, password);
  Serial.println("Connect to the setup network and open http://192.168.4.1/");
  wifiManager.startConfigPortal(name, password);
  portalActive = wifiManager.getConfigPortalActive();
  portalSince = millis();
  if (!portalActive) Serial.println("ERROR: Could not start the Wi-Fi setup portal.");
}

void configureRoutes() {
  server.on("/schedule", HTTP_GET, getSchedule);
  server.on("/status", HTTP_GET, getStatus);
  server.on("/run", HTTP_POST, run);
  server.on("/stop", HTTP_POST, [] { action(false); });
  server.on("/skip", HTTP_POST, [] { action(true); });
  server.on("/api/config", HTTP_GET, getConfiguration);
  server.on("/api/config", HTTP_PUT, putConfiguration);
  server.on("/api/status", HTTP_GET, getStatus);
  server.on("/api/run", HTTP_POST, run);
  server.on("/api/stop", HTTP_POST, [] { action(false); });
  server.on("/api/skip", HTTP_POST, [] { action(true); });
  server.onNotFound([] {
    String path = server.uri() == "/" ? "/index.html" : server.uri();
    String type = path.endsWith(".html") ? "text/html" :
                  path.endsWith(".css") ? "text/css" :
                  path.endsWith(".js") ? "application/javascript" :
                  path.endsWith(".png") ? "image/png" : "text/plain";
    // TODO: Negotiate an alternative for clients that do not accept gzip.
    path += ".gz";
    if (server.method() != HTTP_GET || !websiteReady || !LittleFS.exists(path)) {
      errorResponse(404, "Not found.");
      return;
    }
    File file = LittleFS.open(path, "r");
    server.streamFile(file, type);
    file.close();
  });
}

void loadConfiguration() {
  // TODO: Distinguish an unformatted partition from a damaged configuration filesystem.
  storageReady = configFilesystem.begin(true, "/config", 10, "config");
  if (!storageReady) {
    Serial.println("ERROR: Configuration storage is unavailable.");
    return;
  }
  if (!configFilesystem.exists("/config.json")) {
    Serial.println("Import the existing configuration using tools/import_configuration.py.");
    return;
  }
  File file = configFilesystem.open("/config.json", "r");
  String stored = file.readString();
  file.close();
  DynamicJsonDocument json(jsonCapacity);
  String schedule;
  if (deserializeJson(json, stored) || !applyConfiguration(json.as<JsonVariantConst>(), simulator, schedule)) {
    Serial.println("ERROR: Stored configuration could not be loaded.");
    return;
  }
  savedConfig = stored;
  savedSchedule = schedule;
  configTzTime(json["timezone"].as<const char*>(), "pool.ntp.org", "time.nist.gov");
}
}

void setup() {
  Serial.begin(115200);
  pinMode(0, INPUT_PULLUP);
  pinMode(indicatorPin, OUTPUT);
  digitalWrite(indicatorPin, LOW);
  Serial.println("\nIrrigation firmware: SIMULATION ONLY; relay outputs are disabled.");
  websiteReady = LittleFS.begin(false, "/website", 10, "spiffs");
  if (!websiteReady) Serial.println("ERROR: Website storage is unavailable; upload the website filesystem.");
  loadConfiguration();
  configureRoutes();
  wifiManager.setDebugOutput(false);
  wifiManager.setConfigPortalBlocking(false);
  wifiManager.setConfigPortalTimeout(portalDurationMs / 1000);
  wifiManager.setConnectTimeout(15);
  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  if (!wifiManager.getWiFiIsSaved()) startPortal();
  else WiFi.begin();
}

void loop() {
  uint64_t now = nowMillis();
  digitalWrite(indicatorPin, indicator.high(WiFi.status() == WL_CONNECTED, millis()) ? HIGH : LOW);
  time_t wallTime = time(nullptr);
  struct tm local;
  simulator.tick(now, wallTime >= 1577836800 && localtime_r(&wallTime, &local) ? &local : nullptr);
  bool pressed = digitalRead(0) == LOW;
  if (!pressed) {
    buttonSince = 0;
    buttonHandled = false;
  } else if (!buttonHandled) {
    if (!buttonSince) buttonSince = millis();
    if (static_cast<uint32_t>(millis() - buttonSince) >= setupHoldMs) {
      buttonHandled = true;
      startPortal();
    }
  }
  if (portalActive) {
    wifiManager.process();
    if (static_cast<uint32_t>(millis() - portalSince) >= portalDurationMs &&
        wifiManager.getConfigPortalActive()) {
      wifiManager.stopConfigPortal();
    }
    if (!wifiManager.getConfigPortalActive()) {
      portalActive = false;
      Serial.println("Wi-Fi setup portal closed.");
      if (WiFi.status() != WL_CONNECTED && wifiManager.getWiFiIsSaved()) WiFi.begin();
    }
  } else {
    wl_status_t status = WiFi.status();
    if (status != lastWifiStatus) {
      lastWifiStatus = status;
      if (status == WL_CONNECTED) {
        Serial.print("Device API: http://");
        Serial.println(WiFi.localIP());
      } else {
        Serial.println("Wi-Fi disconnected.");
      }
    }
    if (status == WL_CONNECTED) {
      if (!apiRunning) {
        server.begin();
        apiRunning = true;
      }
      server.handleClient();
    } else if (apiRunning) {
      server.stop();
      apiRunning = false;
    }
  }
  delay(2);
}
