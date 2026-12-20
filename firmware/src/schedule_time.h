#pragma once

#include <stdint.h>

namespace schedule_time {

bool occurrence(int year, int month, int day, int hour, int minute, int64_t& epoch);
bool withinCatchupWindow(int64_t scheduled, int64_t now);

}
