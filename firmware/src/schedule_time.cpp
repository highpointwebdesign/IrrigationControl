#include "schedule_time.h"

#include <initializer_list>
#include <time.h>

namespace schedule_time {

bool occurrence(int year, int month, int day, int hour, int minute, int64_t& epoch) {
  if (month < 1 || month > 12 || day < 1 || day > 31 ||
      hour < 0 || hour > 23 || minute < 0 || minute > 59) return false;
  bool found = false;
  for (int daylight : {-1, 0, 1}) {
    struct tm candidate = {};
    candidate.tm_year = year - 1900;
    candidate.tm_mon = month - 1;
    candidate.tm_mday = day;
    candidate.tm_hour = hour;
    candidate.tm_min = minute;
    candidate.tm_isdst = daylight;
    time_t timestamp = mktime(&candidate);
    if (timestamp == static_cast<time_t>(-1)) continue;
    struct tm actual = {};
    if (!localtime_r(&timestamp, &actual) ||
        actual.tm_year != year - 1900 || actual.tm_mon != month - 1 ||
        actual.tm_mday != day || actual.tm_hour != hour ||
        actual.tm_min != minute || actual.tm_sec != 0) continue;
    int64_t value = static_cast<int64_t>(timestamp);
    if (!found || value < epoch) {
      epoch = value;
      found = true;
    }
  }
  return found;
}

bool withinCatchupWindow(int64_t scheduled, int64_t now) {
  return scheduled > 0 && now >= scheduled &&
         static_cast<uint64_t>(now - scheduled) <= 4 * 60 * 60;
}

}
