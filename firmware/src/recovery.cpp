#include "recovery.h"

#include <limits.h>

namespace recovery {

bool valid(const Snapshot& snapshot) {
  if (!snapshot.active) return true;
  if (snapshot.steps.empty() || snapshot.steps.size() > 16 ||
      snapshot.position >= snapshot.steps.size() ||
      snapshot.slotStart <= 0 || snapshot.lastTransition < snapshot.slotStart) return false;
  bool seen[17] = {};
  int64_t end = snapshot.slotStart;
  for (size_t i = 0; i < snapshot.steps.size(); ++i) {
    const Step& step = snapshot.steps[i];
    if (step.zone < 1 || step.zone > 16 || seen[step.zone] || step.seconds == 0) return false;
    seen[step.zone] = true;
    if (i >= snapshot.position) {
      if (end > INT64_MAX - step.seconds) return false;
      end += step.seconds;
    }
  }
  return snapshot.lastTransition < snapshot.slotStart + snapshot.steps[snapshot.position].seconds;
}

bool encode(const Snapshot& snapshot, JsonObject output) {
  if (!valid(snapshot) || output.isNull() || !output["active"].set(snapshot.active)) return false;
  if (!snapshot.active) return true;
  if (!output["position"].set(snapshot.position) || !output["slot_start"].set(snapshot.slotStart) ||
      !output["last_transition"].set(snapshot.lastTransition)) return false;
  JsonArray steps = output.createNestedArray("steps");
  if (steps.isNull()) return false;
  for (const Step& step : snapshot.steps) {
    JsonObject item = steps.createNestedObject();
    if (item.isNull() || !item["zone"].set(step.zone) || !item["seconds"].set(step.seconds)) return false;
  }
  return true;
}

bool decode(JsonVariantConst input, Snapshot& snapshot) {
  JsonObjectConst object = input.as<JsonObjectConst>();
  if (object.isNull() || !object["active"].is<bool>()) return false;
  Snapshot candidate;
  candidate.active = object["active"].as<bool>();
  if (candidate.active) {
    if (!object["position"].is<uint32_t>() || !object["slot_start"].is<int64_t>() ||
        !object["last_transition"].is<int64_t>() || !object["steps"].is<JsonArrayConst>()) return false;
    candidate.position = object["position"].as<uint32_t>();
    candidate.slotStart = object["slot_start"].as<int64_t>();
    candidate.lastTransition = object["last_transition"].as<int64_t>();
    JsonArrayConst steps = object["steps"].as<JsonArrayConst>();
    if (steps.size() > 16) return false;
    for (JsonVariantConst value : steps) {
      JsonObjectConst step = value.as<JsonObjectConst>();
      if (step.isNull() || !step["zone"].is<int>() || !step["seconds"].is<uint32_t>()) return false;
      candidate.steps.push_back({step["zone"].as<int>(), step["seconds"].as<uint32_t>()});
    }
  }
  if (!valid(candidate)) return false;
  snapshot = candidate;
  return true;
}

Result advance(Snapshot& snapshot, int64_t now) {
  if (!valid(snapshot)) return Result::invalid;
  if (!snapshot.active) return Result::idle;
  if (now < snapshot.lastTransition) return Result::invalid;
  while (snapshot.position < snapshot.steps.size()) {
    int64_t end = snapshot.slotStart + snapshot.steps[snapshot.position].seconds;
    if (now < end) return Result::active;
    snapshot.slotStart = end;
    snapshot.lastTransition = end;
    ++snapshot.position;
  }
  snapshot.active = false;
  return Result::finished;
}

Result skip(Snapshot& snapshot, int64_t now) {
  Result state = advance(snapshot, now);
  if (state != Result::active) return state;
  ++snapshot.position;
  snapshot.slotStart = now;
  snapshot.lastTransition = now;
  if (snapshot.position == snapshot.steps.size()) {
    snapshot.active = false;
    return Result::finished;
  }
  return Result::active;
}

void stop(Snapshot& snapshot, int64_t now) {
  snapshot.active = false;
  snapshot.lastTransition = now;
}

}
