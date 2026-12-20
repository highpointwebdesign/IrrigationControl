#pragma once

#include <ArduinoJson.h>
#include <stdint.h>
#include <vector>

namespace recovery {

struct Step {
  int zone;
  uint32_t seconds;
};

struct Snapshot {
  bool active = false;
  uint32_t position = 0;
  int64_t slotStart = 0;
  int64_t lastTransition = 0;
  std::vector<Step> steps;
};

enum class Result { invalid, idle, active, finished };

bool valid(const Snapshot& snapshot);
bool encode(const Snapshot& snapshot, JsonObject output);
bool decode(JsonVariantConst input, Snapshot& snapshot);
Result advance(Snapshot& snapshot, int64_t now);
Result skip(Snapshot& snapshot, int64_t now);
void stop(Snapshot& snapshot, int64_t now);

}
