#include <assert.h>
#include <stdlib.h>
#include <time.h>

#include "schedule_time.h"

int main() {
  setenv("TZ", "CST6CDT,M3.2.0,M11.1.0", 1);
  tzset();
  int64_t epoch = 0;
  assert(!schedule_time::occurrence(2026, 3, 8, 2, 30, epoch));
  assert(schedule_time::occurrence(2026, 11, 1, 1, 30, epoch));
  assert(epoch == 1793514600);
  assert(schedule_time::occurrence(2026, 3, 8, 3, 0, epoch));
  assert(!schedule_time::occurrence(2026, 2, 30, 12, 0, epoch));
  assert(schedule_time::withinCatchupWindow(100000, 114400));
  assert(!schedule_time::withinCatchupWindow(100000, 114401));
  assert(!schedule_time::withinCatchupWindow(100000, 99999));
}
