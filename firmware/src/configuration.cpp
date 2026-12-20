#include "configuration.h"

void makeDeviceSchedule(JsonVariantConst config, JsonDocument& device) {
  device["version"] = config["version"];
  device["tz"] = config["timezone"];
  int zoneCount = config["zone_count"].as<int>();
  device["zone_count"] = zoneCount;
  JsonArray deviceZones = device.createNestedArray("zones");
  bool enabled[17] = {};
  for (JsonObjectConst zone : config["zones"].as<JsonArrayConst>()) {
    int id = zone["id"].as<int>();
    if (id > zoneCount) continue;
    enabled[id] = zone["enabled"].as<bool>();
    JsonObject item = deviceZones.createNestedObject();
    item["id"] = id;
    item["relay"] = zone["relay_channel"];
    item["enabled"] = zone["enabled"];
    item["max_minutes"] = zone["max_minutes"];
  }
  JsonArray deviceSchedules = device.createNestedArray("schedules");
  for (JsonObjectConst source : config["schedules"].as<JsonArrayConst>()) {
    if (!source["enabled"].as<bool>()) continue;
    JsonObject item = deviceSchedules.createNestedObject();
    item["id"] = source["id"];
    item["name"] = source["name"];
    item["enabled"] = true;
    item["start"] = source["start"];
    item["days"] = source["days"];
    JsonArray steps = item.createNestedArray("steps");
    for (JsonObjectConst step : source["steps"].as<JsonArrayConst>()) {
      int id = step["zone"].as<int>();
      if (id <= zoneCount && enabled[id]) steps.add(step);
    }
    if (steps.size() == 0) deviceSchedules.remove(deviceSchedules.size() - 1);
  }
}
