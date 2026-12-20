#pragma once

#include <stdint.h>

class Indicator {
 public:
  void commandReceived(uint32_t now) {
    flashStarted_ = now;
    flashing_ = true;
  }

  bool high(bool connected, uint32_t now) {
    if (flashing_ && static_cast<uint32_t>(now - flashStarted_) >= 150) flashing_ = false;
    if (!connected) return (now / 125) % 2 == 0;
    return !flashing_;
  }

 private:
  uint32_t flashStarted_ = 0;
  bool flashing_ = false;
};
