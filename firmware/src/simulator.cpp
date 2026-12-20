#include "simulator.h"

#include <limits.h>
#include <ctype.h>
#include <string.h>

namespace {
bool integer(JsonVariantConst value, int minimum, int maximum) {
  return value.is<int>() && value.as<int>() >= minimum && value.as<int>() <= maximum;
}

bool validTimezone(const char* tz) {
  if (!tz || !*tz || strlen(tz) > 128) return false;
  for (const char* c = tz; *c; ++c) {
    if (!isalnum(static_cast<unsigned char>(*c)) && !strchr("<>,.+:/-", *c)) return false;
  }
  return true;
}

bool validTime(const char* time) {
  return time && strlen(time) == 5 && isdigit(static_cast<unsigned char>(time[0])) &&
         isdigit(static_cast<unsigned char>(time[1])) && time[2] == ':' &&
         isdigit(static_cast<unsigned char>(time[3])) &&
         isdigit(static_cast<unsigned char>(time[4])) &&
         (time[0] - '0') * 10 + time[1] - '0' < 24 &&
         (time[3] - '0') * 10 + time[4] - '0' < 60;
}
}

bool Simulator::readSteps(JsonVariantConst input, std::vector<Step>& steps,
                          const int* maximums, std::string& error) const {
  if (!input.is<JsonArrayConst>() || input.as<JsonArrayConst>().size() == 0) {
    error = "At least one step is required.";
    return false;
  }
  bool seen[17] = {};
  for (JsonVariantConst value : input.as<JsonArrayConst>()) {
    JsonObjectConst step = value.as<JsonObjectConst>();
    if (step.isNull() || !integer(step["zone"], 1, 16)) {
      error = "Steps must use distinct, enabled zones.";
      return false;
    }
    int zone = step["zone"].as<int>();
    if (seen[zone] || maximums[zone] == 0) {
      error = "Steps must use distinct, enabled zones.";
      return false;
    }
    if (!integer(step["minutes"], 1, maximums[zone])) {
      error = "Step minutes must be within the zone maximum.";
      return false;
    }
    seen[zone] = true;
    steps.push_back({zone, step["minutes"].as<int>()});
  }
  return true;
}

bool Simulator::setSchedule(JsonVariantConst document, std::string& error) {
  JsonObjectConst doc = document.as<JsonObjectConst>();
  if (doc.isNull() || !integer(doc["version"], 0, INT_MAX)) {
    error = "Version must be a nonnegative integer.";
    return false;
  }
  if (!doc["tz"].is<const char*>() || !validTimezone(doc["tz"].as<const char*>())) {
    error = "A POSIX time zone is required.";
    return false;
  }
  if (!integer(doc["zone_count"], 1, 16)) {
    error = "Zone count must be between 1 and 16.";
    return false;
  }
  if (!doc["zones"].is<JsonArrayConst>() || !doc["schedules"].is<JsonArrayConst>()) {
    error = "Zones and schedules must be arrays.";
    return false;
  }
  bool ids[17] = {}, relays[17] = {};
  int maximums[17] = {};
  for (JsonVariantConst value : doc["zones"].as<JsonArrayConst>()) {
    JsonObjectConst zone = value.as<JsonObjectConst>();
    if (zone.isNull() || !integer(zone["id"], 1, doc["zone_count"].as<int>()) ||
        !integer(zone["relay"], 1, 16)) {
      error = "Zone IDs and relay channels must be in range.";
      return false;
    }
    int id = zone["id"].as<int>(), relay = zone["relay"].as<int>();
    if (ids[id] || relays[relay]) {
      error = "Zone IDs and relay channels must be unique.";
      return false;
    }
    if (!zone["enabled"].is<bool>() || !integer(zone["max_minutes"], 1, INT_MAX)) {
      error = "Each zone requires enabled and positive max_minutes.";
      return false;
    }
    ids[id] = true;
    relays[relay] = true;
    if (zone["enabled"].as<bool>()) maximums[id] = zone["max_minutes"].as<int>();
  }
  std::vector<int> scheduleIds;
  std::vector<Schedule> schedules;
  for (JsonVariantConst value : doc["schedules"].as<JsonArrayConst>()) {
    JsonObjectConst schedule = value.as<JsonObjectConst>();
    if (schedule.isNull() || !integer(schedule["id"], 1, INT_MAX)) {
      error = "Each schedule requires a positive ID.";
      return false;
    }
    int id = schedule["id"].as<int>();
    for (int previous : scheduleIds) {
      if (previous == id) {
        error = "Schedule IDs must be unique.";
        return false;
      }
    }
    scheduleIds.push_back(id);
    const char* name = schedule["name"].as<const char*>();
    bool nonspace = false;
    if (name) for (const char* c = name; *c; ++c) {
      if (!isspace(static_cast<unsigned char>(*c))) nonspace = true;
    }
    if (!schedule["name"].is<const char*>() || !nonspace ||
        !schedule["enabled"].is<bool>() || !schedule["start"].is<const char*>() ||
        !validTime(schedule["start"].as<const char*>())) {
      error = "Each schedule requires a name, enabled flag and HH:MM start.";
      return false;
    }
    if (!schedule["days"].is<JsonArrayConst>() || schedule["days"].size() == 0) {
      error = "Schedule days must be unique values from 0 to 6.";
      return false;
    }
    bool days[7] = {};
    for (JsonVariantConst day : schedule["days"].as<JsonArrayConst>()) {
      if (!integer(day, 0, 6) || days[day.as<int>()]) {
        error = "Schedule days must be unique values from 0 to 6.";
        return false;
      }
      days[day.as<int>()] = true;
    }
    std::vector<Step> steps;
    if (!readSteps(schedule["steps"], steps, maximums, error)) return false;
    const char* start = schedule["start"].as<const char*>();
    Schedule item = {};
    item.id = id;
    item.name = name;
    item.enabled = schedule["enabled"].as<bool>();
    item.hour = (start[0] - '0') * 10 + start[1] - '0';
    item.minute = (start[3] - '0') * 10 + start[4] - '0';
    memcpy(item.days, days, sizeof(days));
    item.steps = steps;
    item.lastDay = -1;
    for (const Schedule& previous : schedules_) {
      if (previous.id == id) item.lastDay = previous.lastDay;
    }
    schedules.push_back(item);
  }
  version_ = doc["version"].as<int>();
  memcpy(maximums_, maximums, sizeof(maximums_));
  schedules_ = schedules;
  return true;
}

bool Simulator::run(JsonVariantConst document, uint64_t now, std::string& error) {
  JsonObjectConst body = document.as<JsonObjectConst>();
  const char* source = body["source"].as<const char*>();
  if (body.isNull() || !body["source"].is<const char*>() ||
      (strcmp(source, "manual") && strcmp(source, "run_all"))) {
    error = "Source must be manual or run_all.";
    return false;
  }
  if (body.containsKey("schedule_id") &&
      (strcmp(source, "manual") || !integer(body["schedule_id"], 1, INT_MAX))) {
    error = "Schedule ID must be a positive integer for a manual run.";
    return false;
  }
  std::vector<Step> steps;
  if (!readSteps(body["steps"], steps, maximums_, error)) return false;
  source_ = source;
  scheduleId_ = body.containsKey("schedule_id") ? body["schedule_id"].as<int>() : 0;
  queue_ = steps;
  runStartedAt_ = now;
  startNext(now);
  return true;
}

void Simulator::startNext(uint64_t now) {
  if (queue_.empty()) {
    running_ = false;
    return;
  }
  active_ = queue_.front();
  queue_.erase(queue_.begin());
  zoneStartedAt_ = now;
  endsAt_ = now + static_cast<uint64_t>(active_.minutes) * 60000;
  running_ = true;
}

void Simulator::tick(uint64_t now, const tm* localTime) {
  while (running_ && now >= endsAt_) startNext(endsAt_);
  if (!localTime) return;
  int day = localTime->tm_year * 366 + localTime->tm_yday;
  for (Schedule& schedule : schedules_) {
    if (!schedule.enabled || !schedule.days[localTime->tm_wday] ||
        schedule.hour != localTime->tm_hour || schedule.minute != localTime->tm_min ||
        schedule.lastDay == day) continue;
    schedule.lastDay = day;
    if (running_) continue;
    source_ = "schedule";
    label_ = schedule.name;
    scheduleId_ = schedule.id;
    queue_ = schedule.steps;
    runStartedAt_ = now;
    startNext(now);
  }
}

void Simulator::stop() {
  queue_.clear();
  running_ = false;
}

void Simulator::skip(uint64_t now) {
  tick(now);
  if (running_) startNext(now);
}

void Simulator::status(JsonObject output, uint64_t now) {
  tick(now);
  output["version"] = version_;
  if (running_) {
    JsonObject active = output.createNestedObject("active");
    active["zone"] = active_.zone;
    active["seconds_left"] = (endsAt_ - now + 999) / 1000;
    active["zone_elapsed_s"] = (now - zoneStartedAt_) / 1000;
    active["run_elapsed_s"] = (now - runStartedAt_) / 1000;
    active["source"] = source_;
    active["label"] = source_ == "schedule" ? label_ :
                      source_ == "manual" ? "Manual" : "Run All";
    if (scheduleId_) active["schedule_id"] = scheduleId_;
  } else {
    output["active"] = nullptr;
  }
  JsonArray queue = output.createNestedArray("queue");
  for (const Step& step : queue_) {
    JsonObject item = queue.createNestedObject();
    item["zone"] = step.zone;
    item["minutes"] = step.minutes;
  }
  output["uptime_s"] = now / 1000;
  output["mock"] = true;
}
