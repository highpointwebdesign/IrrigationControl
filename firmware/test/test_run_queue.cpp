#include <assert.h>

#include "run_queue.h"

int main() {
  using namespace run_queue;
  const int64_t start = 100000;
  State state;
  Occurrence first = {1, start}, second = {2, start + 60}, third = {3, start + 120};
  assert(due(state, first, start) == Decision::start);
  assert(due(state, second, start + 60) == Decision::queued);
  assert(due(state, third, start + 120) == Decision::queued);
  assert(due(state, second, start + 120) == Decision::duplicate);
  DynamicJsonDocument saved(2048);
  assert(encode(state, saved.to<JsonObject>()));
  State restored;
  assert(decode(saved.as<JsonVariantConst>(), restored));
  assert(restored.pending.size() == 2 && restored.pending[0].scheduleId == 2);
  assert(restored.pending[1].scheduleId == 3 && restored.mode == Mode::automatic);
  saved["pending"][0]["id"] = 99;
  assert(!decode(saved.as<JsonVariantConst>(), restored));
  assert(restored.pending[0].scheduleId == 2);
  Occurrence nextRun = {};
  std::vector<Occurrence> expired;
  assert(!next(state, start + 180, nextRun, expired));
  state.mode = Mode::idle;
  assert(next(state, start + 180, nextRun, expired) && nextRun.scheduleId == 2);
  state.mode = Mode::idle;
  assert(next(state, start + 240, nextRun, expired) && nextRun.scheduleId == 3);

  State manual;
  manual.mode = Mode::manual;
  assert(due(manual, first, start) == Decision::skippedManual);
  manual.mode = Mode::idle;
  assert(due(manual, first, start + 60) == Decision::duplicate);
  assert(manual.pending.empty());

  State delayed;
  delayed.mode = Mode::automatic;
  assert(due(delayed, first, start) == Decision::queued);
  assert(due(delayed, second, start + 60) == Decision::queued);
  delayed.mode = Mode::idle;
  assert(next(delayed, start + 14401, nextRun, expired));
  assert(expired.size() == 1 && expired[0].scheduleId == 1 && nextRun.scheduleId == 2);
  assert(due(delayed, third, start + 14521) == Decision::expired);

  State boundary;
  boundary.mode = Mode::automatic;
  assert(due(boundary, first, start) == Decision::queued);
  boundary.mode = Mode::idle;
  std::vector<Occurrence> noneExpired;
  assert(next(boundary, start + 14400, nextRun, noneExpired));
  assert(noneExpired.empty());
  assert(due(boundary, {0, start}, start) == Decision::invalid);
  assert(due(boundary, {4, start + 1}, start) == Decision::invalid);
}
