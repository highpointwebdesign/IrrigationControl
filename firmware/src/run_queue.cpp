#include "run_queue.h"

#include "schedule_time.h"

namespace run_queue {

namespace {
bool same(const Occurrence& left, const Occurrence& right) {
  return left.scheduleId == right.scheduleId && left.scheduledAt == right.scheduledAt;
}

bool valid(const State& state) {
  if (state.mode != Mode::idle && state.mode != Mode::automatic && state.mode != Mode::manual) return false;
  for (size_t i = 0; i < state.handled.size(); ++i) {
    if (state.handled[i].scheduleId <= 0 || state.handled[i].scheduledAt <= 0) return false;
    for (size_t j = 0; j < i; ++j) if (same(state.handled[i], state.handled[j])) return false;
  }
  for (size_t i = 0; i < state.pending.size(); ++i) {
    bool seen = false;
    for (const Occurrence& item : state.handled) if (same(item, state.pending[i])) seen = true;
    if (!seen) return false;
    for (size_t j = 0; j < i; ++j) if (same(state.pending[i], state.pending[j])) return false;
  }
  return true;
}

bool writeItems(JsonArray output, const std::vector<Occurrence>& items) {
  if (output.isNull()) return false;
  for (const Occurrence& item : items) {
    JsonObject value = output.createNestedObject();
    if (value.isNull() || !value["id"].set(item.scheduleId) || !value["at"].set(item.scheduledAt)) return false;
  }
  return true;
}

bool readItems(JsonVariantConst input, std::vector<Occurrence>& items) {
  if (!input.is<JsonArrayConst>()) return false;
  for (JsonVariantConst value : input.as<JsonArrayConst>()) {
    JsonObjectConst object = value.as<JsonObjectConst>();
    if (object.isNull() || !object["id"].is<int>() || !object["at"].is<int64_t>()) return false;
    items.push_back({object["id"].as<int>(), object["at"].as<int64_t>()});
  }
  return true;
}
}

bool encode(const State& state, JsonObject output) {
  if (!valid(state) || output.isNull() || !output["mode"].set(static_cast<int>(state.mode))) return false;
  return writeItems(output.createNestedArray("pending"), state.pending) &&
         writeItems(output.createNestedArray("handled"), state.handled);
}

bool decode(JsonVariantConst input, State& state) {
  JsonObjectConst object = input.as<JsonObjectConst>();
  if (object.isNull() || !object["mode"].is<int>()) return false;
  int mode = object["mode"].as<int>();
  if (mode < 0 || mode > 2) return false;
  State candidate;
  candidate.mode = static_cast<Mode>(mode);
  if (!readItems(object["pending"], candidate.pending) ||
      !readItems(object["handled"], candidate.handled) || !valid(candidate)) return false;
  state = candidate;
  return true;
}

Decision due(State& state, Occurrence occurrence, int64_t now) {
  if (occurrence.scheduleId <= 0 || occurrence.scheduledAt <= 0 || now < occurrence.scheduledAt) {
    return Decision::invalid;
  }
  for (const Occurrence& handled : state.handled) {
    if (same(handled, occurrence)) {
      return Decision::duplicate;
    }
  }
  state.handled.push_back(occurrence);
  if (!schedule_time::withinCatchupWindow(occurrence.scheduledAt, now)) return Decision::expired;
  if (state.mode == Mode::manual) return Decision::skippedManual;
  if (state.mode == Mode::automatic) {
    state.pending.push_back(occurrence);
    return Decision::queued;
  }
  state.mode = Mode::automatic;
  return Decision::start;
}

bool next(State& state, int64_t now, Occurrence& result, std::vector<Occurrence>& expired) {
  if (state.mode != Mode::idle) return false;
  while (!state.pending.empty()) {
    Occurrence item = state.pending.front();
    if (now < item.scheduledAt) return false;
    state.pending.erase(state.pending.begin());
    if (!schedule_time::withinCatchupWindow(item.scheduledAt, now)) {
      expired.push_back(item);
      continue;
    }
    state.mode = Mode::automatic;
    result = item;
    return true;
  }
  return false;
}

}
