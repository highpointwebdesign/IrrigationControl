#include <Arduino.h>
#include <ArduinoJson.h>
#include <Preferences.h>
#include <WebServer.h>
#include <WiFi.h>
#include <WiFiManager.h>
#include <esp_system.h>
#include <time.h>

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
Preferences preferences;
Simulator simulator;
Indicator indicator;
String savedSchedule;
bool storageReady = false;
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

void setTimezone(JsonVariantConst document) {
  configTzTime(document["tz"].as<const char*>(), "pool.ntp.org", "time.nist.gov");
}

void putSchedule() {
  indicator.commandReceived(millis());
  digitalWrite(indicatorPin, LOW);
  DynamicJsonDocument json(jsonCapacity);
  if (!readBody(json)) return;
  std::string error;
  Simulator candidate = simulator;
  if (!candidate.setSchedule(json.as<JsonVariantConst>(), error)) {
    errorResponse(400, error.c_str());
    return;
  }
  if (!storageReady) {
    errorResponse(500, "Schedule storage is unavailable.");
    return;
  }
  String canonical;
  serializeJson(json, canonical);
  if (canonical.length() > maxBodyBytes) {
    errorResponse(400, "The schedule is too large to store.");
    return;
  }
  if (preferences.putString("schedule", canonical) != canonical.length()) {
    errorResponse(500, "Could not persist schedule.");
    return;
  }
  savedSchedule = canonical;
  simulator = candidate;
  setTimezone(json.as<JsonVariantConst>());
  StaticJsonDocument<128> result;
  result["ok"] = true;
  result["version"] = json["version"].as<int>();
  respond(200, result);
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
  server.on("/schedule", HTTP_PUT, putSchedule);
  server.on("/schedule", HTTP_GET, getSchedule);
  server.on("/status", HTTP_GET, getStatus);
  server.on("/run", HTTP_POST, run);
  server.on("/stop", HTTP_POST, [] { action(false); });
  server.on("/skip", HTTP_POST, [] { action(true); });
  server.onNotFound([] { errorResponse(404, "Not found."); });
}

void loadSchedule() {
  storageReady = preferences.begin("irrigation", false);
  if (!storageReady) {
    Serial.println("ERROR: Schedule storage is unavailable.");
    return;
  }
  if (!preferences.isKey("schedule")) return;
  String stored = preferences.getString("schedule", "");
  if (stored.isEmpty()) return;
  DynamicJsonDocument json(jsonCapacity);
  std::string error;
  if (stored.length() > maxBodyBytes || deserializeJson(json, stored) ||
      !simulator.setSchedule(json.as<JsonVariantConst>(), error)) {
    Serial.println("ERROR: Stored schedule is invalid; upload a valid schedule.");
    return;
  }
  savedSchedule = stored;
  setTimezone(json.as<JsonVariantConst>());
}
}

void setup() {
  Serial.begin(115200);
  pinMode(0, INPUT_PULLUP);
  pinMode(indicatorPin, OUTPUT);
  digitalWrite(indicatorPin, LOW);
  Serial.println("\nIrrigation firmware: SIMULATION ONLY; relay outputs are disabled.");
  loadSchedule();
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
