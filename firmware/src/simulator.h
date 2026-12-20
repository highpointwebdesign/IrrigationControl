#pragma once

#include <ArduinoJson.h>
#include <stdint.h>
#include <string>
#include <time.h>
#include <vector>

class Simulator {
 public:
  bool setSchedule(JsonVariantConst document, std::string& error);
  bool run(JsonVariantConst document, uint64_t now, std::string& error);
  void stop();
  void skip(uint64_t now);
  void tick(uint64_t now, const tm* localTime = nullptr);
  void status(JsonObject output, uint64_t now);

 private:
  struct Step {
    int zone;
    int minutes;
  };
  struct Schedule {
    int id;
    std::string name;
    bool enabled;
    int hour;
    int minute;
    bool days[7];
    std::vector<Step> steps;
    int lastDay;
  };
  bool readSteps(JsonVariantConst input, std::vector<Step>& steps,
                 const int* maximums, std::string& error) const;
  void startNext(uint64_t now);

  int version_ = -1;
  int scheduleId_ = 0;
  int maximums_[17] = {};
  std::vector<Schedule> schedules_;
  std::vector<Step> queue_;
  Step active_ = {};
  bool running_ = false;
  uint64_t runStartedAt_ = 0;
  uint64_t zoneStartedAt_ = 0;
  uint64_t endsAt_ = 0;
  std::string source_;
  std::string label_;
};
