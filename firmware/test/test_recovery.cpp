#include <assert.h>
#include <stdint.h>
#include <limits.h>

#include "recovery.h"

using recovery::Result;
using recovery::Snapshot;
using recovery::Step;

int main() {
  const int64_t start = 1735740300;
  Snapshot run;
  run.active = true;
  run.slotStart = start;
  run.lastTransition = start;
  run.steps = {{1, 300}, {2, 600}, {4, 1200}, {10, 1800}};

  Snapshot resumed = run;
  assert(recovery::advance(resumed, start + 13 * 60) == Result::active);
  assert(resumed.steps[resumed.position].zone == 2);
  assert(resumed.slotStart + resumed.steps[resumed.position].seconds - (start + 13 * 60) == 120);
  assert(recovery::advance(resumed, start + 15 * 60) == Result::active);
  assert(resumed.steps[resumed.position].zone == 4);
  assert(recovery::advance(resumed, start + 65 * 60) == Result::finished);
  assert(recovery::advance(resumed, start + 66 * 60) == Result::idle);

  Snapshot skipped = run;
  assert(recovery::skip(skipped, start + 60) == Result::active);
  assert(skipped.steps[skipped.position].zone == 2 && skipped.slotStart == start + 60);
  DynamicJsonDocument record(2048);
  assert(recovery::encode(skipped, record.to<JsonObject>()));
  Snapshot loaded;
  assert(recovery::decode(record.as<JsonVariantConst>(), loaded));
  assert(loaded.position == skipped.position && loaded.slotStart == skipped.slotStart);
  StaticJsonDocument<32> tooSmall;
  assert(!recovery::encode(skipped, tooSmall.to<JsonObject>()));
  record["steps"][1]["zone"] = 1;
  assert(!recovery::decode(record.as<JsonVariantConst>(), loaded));
  assert(loaded.position == skipped.position && loaded.steps[1].zone == 2);
  assert(recovery::advance(skipped, start + 12 * 60) == Result::active);
  assert(skipped.steps[skipped.position].zone == 4);
  recovery::stop(skipped, start + 13 * 60);
  assert(recovery::advance(skipped, start + 14 * 60) == Result::idle);

  Snapshot backwards = run;
  assert(recovery::advance(backwards, start - 1) == Result::invalid);
  Snapshot duplicate = run;
  duplicate.steps[1].zone = 1;
  assert(recovery::advance(duplicate, start) == Result::invalid);
  Snapshot overflow = run;
  overflow.slotStart = INT64_MAX - 100;
  overflow.lastTransition = overflow.slotStart;
  assert(recovery::advance(overflow, overflow.slotStart) == Result::invalid);
}
