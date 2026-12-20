#pragma once

#include <ArduinoJson.h>
#include <stdint.h>
#include <vector>

namespace run_queue {

struct Occurrence {
  int scheduleId;
  int64_t scheduledAt;
};

enum class Mode { idle, automatic, manual };
enum class Decision { start, queued, skippedManual, expired, duplicate, invalid };

struct State {
  Mode mode = Mode::idle;
  std::vector<Occurrence> pending;
  std::vector<Occurrence> handled;
};

Decision due(State& state, Occurrence occurrence, int64_t now);
bool next(State& state, int64_t now, Occurrence& result, std::vector<Occurrence>& expired);
bool encode(const State& state, JsonObject output);
bool decode(JsonVariantConst input, State& state);

}
