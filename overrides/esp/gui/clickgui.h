#pragma once
#include "imgui.h"
#include <algorithm>
#include <cmath>
#include <cstdio>

// ClickGUI in the Leontap style, drawn with ImGui's draw lists on top of the
// cheat's own settings (tt.h). Only the tabs/rows that are actually wired to
// the ESP are present.
namespace Leon {
struct Color {
    float hue = 225, sat = 100, brightness = 100, speed = 50;
    int mode = 0;
    double next = 0;
};
struct State {
    int tab = 0;
    bool light = false, animations = true;
};
void Draw(State &st);
} // namespace Leon
