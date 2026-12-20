#include <ArduinoJson.h>
#include <assert.h>
#include <stdint.h>
#include <string>

#include "configuration.h"
#include "indicator.h"
#include "simulator.h"

static void parse(JsonDocument& json, const char* text) {
  assert(!deserializeJson(json, text));
}

int main() {
  DynamicJsonDocument configuration(4096);
  parse(configuration, R"({
    "version":9,"timezone":"CST6","zone_count":2,
    "zones":[
      {"id":1,"relay_channel":1,"enabled":true,"max_minutes":40},
      {"id":2,"relay_channel":2,"enabled":false,"max_minutes":40},
      {"id":3,"relay_channel":3,"enabled":true,"max_minutes":40}
    ],
    "schedules":[
      {"id":1,"name":"Morning","enabled":true,"start":"06:00","days":[1],
       "steps":[{"zone":3,"minutes":10},{"zone":1,"minutes":5},{"zone":2,"minutes":10}]},
      {"id":2,"name":"Disabled","enabled":false,"start":"07:00","days":[1],
       "steps":[{"zone":1,"minutes":5}]},
      {"id":3,"name":"Unavailable","enabled":true,"start":"08:00","days":[1],
       "steps":[{"zone":2,"minutes":5}]}
    ]
  })");
  DynamicJsonDocument converted(4096);
  makeDeviceSchedule(configuration.as<JsonVariantConst>(), converted);
  assert(converted["zones"].size() == 2);
  assert(converted["schedules"].size() == 1);
  assert(converted["schedules"][0]["steps"].size() == 1);
  assert(converted["schedules"][0]["steps"][0]["zone"] == 1);
  Simulator imported;
  std::string importError;
  assert(imported.setSchedule(converted.as<JsonVariantConst>(), importError));
  tm importTime = {};
  importTime.tm_wday = 1;
  importTime.tm_hour = 6;
  imported.tick(1000, &importTime);
  DynamicJsonDocument importStatus(1024);
  imported.status(importStatus.to<JsonObject>(), 1000);
  assert(importStatus["active"]["zone"] == 1);
  assert(configuration["schedules"][0]["steps"].size() == 3);

  Indicator indicator;
  assert(indicator.high(true, 0));
  indicator.commandReceived(10);
  assert(!indicator.high(true, 10));
  assert(!indicator.high(true, 159));
  assert(indicator.high(true, 160));
  assert(indicator.high(false, 0));
  assert(!indicator.high(false, 125));
  assert(indicator.high(false, 250));
  indicator.commandReceived(UINT32_MAX - 100);
  assert(!indicator.high(true, 20));
  assert(indicator.high(true, 49));

  Simulator device;
  std::string error;
  DynamicJsonDocument schedule(4096);
  parse(schedule, R"({
    "version":4,"tz":"CST6","zone_count":2,
    "zones":[
      {"id":1,"relay":1,"enabled":true,"max_minutes":40},
      {"id":2,"relay":2,"enabled":true,"max_minutes":40}
    ],
    "schedules":[{
      "id":1,"name":"Morning","enabled":true,"start":"06:00","days":[1,3],
      "steps":[{"zone":1,"minutes":2},{"zone":2,"minutes":3}]
    }]
  })");
  assert(device.setSchedule(schedule.as<JsonVariantConst>(), error));
  DynamicJsonDocument status(1024);
  device.status(status.to<JsonObject>(), 86400000);
  assert(status["active"].isNull());

  DynamicJsonDocument invalid(4096);
  invalid.set(schedule);
  invalid["zones"][1]["relay"] = 1;
  assert(!device.setSchedule(invalid.as<JsonVariantConst>(), error));
  invalid.set(schedule);
  invalid["schedules"][0]["days"].add(1);
  assert(!device.setSchedule(invalid.as<JsonVariantConst>(), error));
  invalid.set(schedule);
  invalid["schedules"][0]["steps"][1]["minutes"] = 41;
  assert(!device.setSchedule(invalid.as<JsonVariantConst>(), error));
  invalid.set(schedule);
  invalid["zones"][0]["enabled"] = "true";
  assert(!device.setSchedule(invalid.as<JsonVariantConst>(), error));

  DynamicJsonDocument request(1024);
  parse(request, R"({"source":"run_all","steps":[{"zone":1,"minutes":1},{"zone":2,"minutes":2}]})");
  assert(device.run(request.as<JsonVariantConst>(), 1000, error));
  status.clear();
  device.status(status.to<JsonObject>(), 1000);
  assert(status["version"] == 4 && status["mock"] == true);
  assert(status["active"]["zone"] == 1 && status["active"]["seconds_left"] == 60);
  assert(status["active"]["zone_elapsed_s"] == 0 && status["active"]["run_elapsed_s"] == 0);
  assert(status["queue"].size() == 1);
  request["steps"][0]["minutes"] = 41;
  assert(!device.run(request.as<JsonVariantConst>(), 2000, error));
  status.clear();
  device.status(status.to<JsonObject>(), 31000);
  assert(status["active"]["zone_elapsed_s"] == 30 && status["active"]["run_elapsed_s"] == 30);
  status.clear();
  device.status(status.to<JsonObject>(), 61000);
  assert(status["active"]["zone"] == 2 && status["active"]["seconds_left"] == 120);
  assert(status["active"]["zone_elapsed_s"] == 0 && status["active"]["run_elapsed_s"] == 60);
  device.skip(62000);
  status.clear();
  device.status(status.to<JsonObject>(), 62000);
  assert(status["active"].isNull());

  parse(request, R"({"source":"manual","schedule_id":1,"steps":[{"zone":2,"minutes":1}]})");
  assert(device.run(request.as<JsonVariantConst>(), 70000, error));
  status.clear();
  device.status(status.to<JsonObject>(), 70001);
  assert(status["active"]["source"] == "manual" && status["active"]["seconds_left"] == 60);
  assert(status["active"]["schedule_id"] == 1);
  request["source"] = "run_all";
  assert(!device.run(request.as<JsonVariantConst>(), 70001, error));
  request["source"] = "manual";
  device.stop();
  status.clear();
  device.status(status.to<JsonObject>(), 70002);
  assert(status["active"].isNull() && status["queue"].size() == 0);

  assert(device.run(request.as<JsonVariantConst>(), 100000, error));
  request.remove("schedule_id");
  assert(device.run(request.as<JsonVariantConst>(), 100000, error));
  status.clear();
  device.status(status.to<JsonObject>(), 100000);
  assert(!status["active"].containsKey("schedule_id"));
  status.clear();
  device.status(status.to<JsonObject>(), 160000);
  assert(status["active"].isNull());

  tm monday = {};
  monday.tm_year = 126;
  monday.tm_yday = 1;
  monday.tm_wday = 1;
  monday.tm_hour = 6;
  device.tick(200000, &monday);
  status.clear();
  device.status(status.to<JsonObject>(), 200000);
  assert(status["active"]["source"] == "schedule");
  assert(status["active"]["label"] == "Morning" && status["active"]["schedule_id"] == 1);
  assert(status["active"]["zone"] == 1 && status["queue"][0]["zone"] == 2);
  assert(status["active"]["zone_elapsed_s"] == 0 && status["active"]["run_elapsed_s"] == 0);
  device.tick(320000, &monday);
  status.clear();
  device.status(status.to<JsonObject>(), 320000);
  assert(status["active"]["zone"] == 2);
  assert(status["active"]["zone_elapsed_s"] == 0 && status["active"]["run_elapsed_s"] == 120);
  device.stop();
  assert(device.setSchedule(schedule.as<JsonVariantConst>(), error));
  device.tick(321000, &monday);
  status.clear();
  device.status(status.to<JsonObject>(), 321000);
  assert(status["active"].isNull());

  tm tuesday = monday;
  tuesday.tm_wday = 2;
  tuesday.tm_yday = 2;
  device.tick(400000, &tuesday);
  status.clear();
  device.status(status.to<JsonObject>(), 400000);
  assert(status["active"].isNull());

  monday.tm_yday = 8;
  assert(device.run(request.as<JsonVariantConst>(), 500000, error));
  device.tick(500000, &monday);
  device.stop();
  device.tick(501000, &monday);
  status.clear();
  device.status(status.to<JsonObject>(), 501000);
  assert(status["active"].isNull());

  Simulator disabled;
  schedule["schedules"][0]["enabled"] = false;
  assert(disabled.setSchedule(schedule.as<JsonVariantConst>(), error));
  disabled.tick(600000, &monday);
  status.clear();
  disabled.status(status.to<JsonObject>(), 600000);
  assert(status["active"].isNull());
  schedule["schedules"][0]["enabled"] = true;
  assert(disabled.setSchedule(schedule.as<JsonVariantConst>(), error));
  disabled.tick(600001, &monday);
  status.clear();
  disabled.status(status.to<JsonObject>(), 600001);
  assert(status["active"]["zone"] == 1);

  Simulator skipped;
  assert(skipped.setSchedule(schedule.as<JsonVariantConst>(), error));
  parse(request, R"({"source":"manual","steps":[{"zone":1,"minutes":1},{"zone":2,"minutes":1}]})");
  assert(skipped.run(request.as<JsonVariantConst>(), 1000, error));
  skipped.skip(11000);
  status.clear();
  skipped.status(status.to<JsonObject>(), 16000);
  assert(status["active"]["zone"] == 2);
  assert(status["active"]["zone_elapsed_s"] == 5 && status["active"]["run_elapsed_s"] == 15);
  assert(skipped.run(request.as<JsonVariantConst>(), 17000, error));
  status.clear();
  skipped.status(status.to<JsonObject>(), 19000);
  assert(status["active"]["zone_elapsed_s"] == 2 && status["active"]["run_elapsed_s"] == 2);
}
