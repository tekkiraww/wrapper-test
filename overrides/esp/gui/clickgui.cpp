#include "clickgui.h"

#include <cstdint>

// Overlay toggle needs to switch the secure layer on the ESP view.
extern "C" void AXGUISetCaptureHidden(bool hidden);
extern "C" void AXGUIHideMenu(void);

// Cheat settings (defined in esp.mm, same C++ linkage as tt.h declares them).
extern volatile bool esp_enabled;
extern volatile bool esp_box_enabled;
extern volatile bool esp_box_outline;
extern volatile bool esp_box_fill;
extern volatile int esp_box_style;
extern volatile bool esp_snapline;
extern volatile int esp_snapline_origin;
extern volatile bool esp_team_check;
extern volatile bool esp_name_enabled;
extern volatile bool esp_health_enabled;
extern volatile bool esp_health_bar_enabled;
extern volatile bool esp_weapon_enabled;
extern volatile bool esp_weapon_icon_enabled;
extern volatile bool esp_screenshot_safe;
extern volatile float esp_tp_distance;

namespace Leon {

struct UI {
    State &st;
    ImVec2 origin;
    float scale;
    ImU32 fg, edge, bg;
    ImDrawList *dl;
    float y = 0;

    ImVec2 p(float x, float h) { return {origin.x + x * scale, origin.y + h * scale}; }
    void text(const char *, float, float, float = 20.44f, ImU32 = 0);
    void rect(float, float, float, float, float = 10);
    bool hit(const char *, float, float, float, float);
    bool rowToggle(const char *, bool on);
    int rowChoice(const char *, int index, const char *const *list, int count);
    float rowSlider(const char *, float v, float limit, float x, float h, float w, float height);
    void visual();
    void settings();
};

void UI::text(const char *label, float x, float h, float size, ImU32 col) {
    auto f = ImGui::GetFont();
    auto dim = f->CalcTextSizeA(size * scale, 10000, 0, label);
    auto pos = p(x, h);
    dl->AddText(f, size * scale, {pos.x - dim.x / 2, pos.y - dim.y / 2}, col ? col : fg, label);
}

void UI::rect(float x, float h, float w, float height, float r) {
    dl->AddRectFilled(p(x, h), p(x + w, h + height), 0x10000000, r * scale);
    dl->AddRect(p(x, h), p(x + w, h + height), edge, r * scale);
}

bool UI::hit(const char *id, float x, float h, float w, float height) {
    ImGui::SetCursorScreenPos(p(x, h));
    return ImGui::InvisibleButton(id, {w * scale, height * scale});
}

bool UI::rowToggle(const char *name, bool on) {
    rect(0, y, 398, 50);
    bool clicked = hit(name, 0, y, 398, 50);
    if (ImGui::IsItemHovered()) dl->AddRectFilled(p(0, y), p(398, y + 50), 0x12ffffff, 10 * scale);
    if (on) {
        dl->AddLine(p(30, y + 25), p(38, y + 34), fg, 2 * scale);
        dl->AddLine(p(38, y + 34), p(51, y + 14), fg, 2 * scale);
    }
    text(name, 199, y + 25);
    y += 53.75f;
    return clicked ? !on : on;
}

int UI::rowChoice(const char *label, int index, const char *const *list, int count) {
    ImGui::PushID(label);
    rect(0, y, 398, 50);
    rect(179, y + 7, 210, 36, 7);
    text(label, 89, y + 25);
    for (int dir : {-1, 1}) {
        float x = 284 + dir * 86;
        if (hit(dir < 0 ? "prev" : "next", x - 20, y, 40, 50)) index = (index + dir + count) % count;
        for (int i : {-1, 1}) dl->AddLine(p(x + dir * 7, y + 25), p(x - dir * 7, y + 25 + i * 7), fg, 2 * scale);
    }
    text(list[index], 284, y + 25, 19);
    y += 53.75f;
    ImGui::PopID();
    return index;
}

float UI::rowSlider(const char *id, float v, float limit, float x, float h, float w, float height) {
    hit(id, x, h, w, height);
    if (ImGui::IsItemActive()) {
        v = limit * std::clamp((ImGui::GetIO().MousePos.x - p(x, h).x) / (w * scale), 0.f, 1.f);
    }
    float cy = h + height / 2;
    dl->AddRectFilled(p(x, cy - 2), p(x + w, cy + 2), 0x44888888);
    dl->AddRectFilled(p(x, cy - 2), p(x + w * v / limit, cy + 2), fg);
    y += 53.75f;
    return v;
}

void UI::visual() {
    static const char *boxes[] = {"Box", "Corner", "Ticks", "3D"};
    static const char *snaps[] = {"Center", "Top", "Bottom"};

    esp_enabled = rowToggle("Enable ESP", esp_enabled);
    esp_box_enabled = rowToggle("ESP Box", esp_box_enabled);
    esp_box_style = rowChoice("Box Type", esp_box_style, boxes, 4);
    esp_box_fill = rowToggle("Box Fill", esp_box_fill);
    esp_box_outline = rowToggle("Box Outline", esp_box_outline);
    esp_team_check = rowToggle("Team Check", esp_team_check);
    esp_name_enabled = rowToggle("Name", esp_name_enabled);
    esp_health_enabled = rowToggle("HP Text", esp_health_enabled);
    esp_health_bar_enabled = rowToggle("Health Bar", esp_health_bar_enabled);
    esp_snapline = rowToggle("Snapline", esp_snapline);
    esp_snapline_origin = rowChoice("Snapline Origin", esp_snapline_origin, snaps, 3);
    esp_weapon_enabled = rowToggle("Weapon Text", esp_weapon_enabled);
    esp_weapon_icon_enabled = rowToggle("Weapon Icon", esp_weapon_icon_enabled);
}

void UI::settings() {
    bool safe = esp_screenshot_safe;
    bool next = rowToggle("Overlay (Stream Proof)", safe);
    if (next != safe) {
        esp_screenshot_safe = next;
        AXGUISetCaptureHidden(next);
    }
    esp_tp_distance = rowSlider("Camera Distance", esp_tp_distance, 8.0f, 0, y, 398, 50);
    st.light = rowToggle("Light Theme", st.light);
    st.animations = rowToggle("Animations", st.animations);
}

void Draw(State &st) {
    auto size = ImGui::GetIO().DisplaySize;
    if (size.x < 20 || size.y < 20) return;
    float w = 560, h = 328;
    float s = std::min({1.f, (size.x - 12) / w, (size.y - 12) / h});
    auto pos = ImVec2((size.x - w * s) / 2, (size.y - h * s) / 2);
    UI u{st, pos, s,
         st.light ? 0xff1a1d21u : 0xfffafafau,
         st.light ? 0xaa363d49u : 0x88ffffffu,
         st.light ? 0xdbf0faffu : 0xb01b1414u,
         nullptr};

    ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding, {0, 0});
    ImGui::PushStyleVar(ImGuiStyleVar_ItemSpacing, {0, 0});
    ImGui::PushStyleVar(ImGuiStyleVar_WindowBorderSize, 0);
    ImGui::SetNextWindowPos(pos);
    ImGui::SetNextWindowSize({w * s, h * s});
    ImGui::Begin("##Leontap", nullptr,
                 ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove |
                 ImGuiWindowFlags_NoSavedSettings | ImGuiWindowFlags_NoBackground |
                 ImGuiWindowFlags_NoScrollWithMouse);
    auto d = u.dl = ImGui::GetWindowDrawList();

    d->AddRectFilled(u.origin, u.p(w, h), u.bg, 10 * s);
    d->AddRect(u.origin, u.p(w, h), u.fg, 10 * s, 0, 1.4f * s);
    d->AddLine(u.p(0, 56), u.p(w, 56), u.edge, 2 * s);
    d->AddLine(u.p(146, 56), u.p(146, h), u.edge, 2 * s);
    u.text("Standoff 2", 280, 28, 27.44f);

    // Theme button (sun icon).
    if (u.hit("Theme", 23, 0, 80, 56)) st.light = !st.light;
    d->AddCircle(u.p(64, 28), 9 * s, u.fg, 24, 2 * s);
    for (int i = 0; i < 8; i++) {
        float x = std::cos(i * .785398f), yy = std::sin(i * .785398f);
        d->AddLine(u.p(64 + 13 * x, 28 + 13 * yy), u.p(64 + 21 * x, 28 + 21 * yy), u.fg, 2 * s);
    }

    const char *titles[] = {"Visual", "Settings"};
    for (int i = 0; i < 2; i++) {
        float yy = 84 + i * 33.6f;
        if (u.hit(titles[i], 1, yy - 16, 144, 33)) st.tab = i;
        u.text(titles[i], 73, yy, i == st.tab ? 24.92f : 22.4f, i == st.tab ? u.fg : u.edge);
    }

    ImGui::SetCursorScreenPos(u.p(154, 58));
    ImGui::PushID(st.tab);
    ImGui::BeginChild("items", {400 * s, 267 * s}, 0, ImGuiWindowFlags_NoScrollbar);
    u.origin = ImGui::GetCursorScreenPos();
    u.dl = ImGui::GetWindowDrawList();
    u.y = 0;
    if (st.tab == 0) u.visual(); else u.settings();
    ImGui::EndChild();
    ImGui::PopID();

    // Close button (top-right of the header).
    if (u.hit("close", 520, 14, 32, 32)) AXGUIHideMenu();
    d->AddLine(u.p(528, 22), u.p(544, 38), u.fg, 2 * s);
    d->AddLine(u.p(544, 22), u.p(528, 38), u.fg, 2 * s);

    ImGui::End();
    ImGui::PopStyleVar(3);
}

} // namespace Leon
