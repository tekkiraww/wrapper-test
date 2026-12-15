import glob
import json
import os

# The GitHub editor appends a trailing newline to every committed file; the
# parts are slices of a single-line JSON, so those newlines are not content.
blob = ''.join(open(f, encoding='utf-8').read().rstrip('\n')
               for f in sorted(glob.glob('tree.part-*')))
tree = json.loads(blob)

# Theos used to inject these through the Makefile; define them here instead.
CONFIG = '''#ifndef PID_PATH
#define PID_PATH "/tmp/.nw_hud.pid"
#endif
#ifndef NOTIFY_DESTROY_HUD
#define NOTIFY_DESTROY_HUD "com.notes.wrapper.hud.destroy"
#endif
'''

PRELOAD = '''#include <dlfcn.h>
__attribute__((constructor)) static void nw_preload_frameworks(void) {
    dlopen("/usr/lib/libnotify.dylib", RTLD_LAZY);
    dlopen("/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices", RTLD_LAZY);
    dlopen("/System/Library/PrivateFrameworks/GraphicsServices.framework/GraphicsServices", RTLD_LAZY);
    dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_LAZY);
}
'''

# Private frameworks are not in every iPhoneOS SDK; they are resolved at
# runtime through dynamic lookup instead.
PRIVATE_FW = ('BackboardServices', 'SpringBoardServices', 'GraphicsServices')
pbx_path = 'Notes.xcodeproj/project.pbxproj'
if pbx_path in tree:
    lines = tree[pbx_path].split('\n')
    lines = [l for l in lines if not any('%s.framework' % n in l for n in PRIVATE_FW)]
    tree[pbx_path] = '\n'.join(lines)

for path, content in tree.items():
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    if path.endswith(('.m', '.mm')):
        content = CONFIG + content
    if path.endswith('sources/HUDApp.mm'):
        content = PRELOAD + content
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(content)

# Hotfixes applied after unpack (the tree parts are already committed).
# clickgui.cpp is plain C++ and must not include tt.h: it pulls UIKit in.
gui = 'Notes/esp/gui/clickgui.cpp'
if os.path.exists(gui):
    t = open(gui, encoding='utf-8').read()
    if '#include "tt.h"' in t:
        t = t.replace('#include "tt.h"\n', '')
        t = t.replace('extern volatile bool esp_screenshot_safe;',
                      'extern volatile bool esp_enabled;\n'
                      'extern volatile bool esp_box_enabled;\n'
                      'extern volatile bool esp_box_outline;\n'
                      'extern volatile bool esp_box_fill;\n'
                      'extern volatile int esp_box_style;\n'
                      'extern volatile bool esp_snapline;\n'
                      'extern volatile int esp_snapline_origin;\n'
                      'extern volatile bool esp_team_check;\n'
                      'extern volatile bool esp_name_enabled;\n'
                      'extern volatile bool esp_health_enabled;\n'
                      'extern volatile bool esp_health_bar_enabled;\n'
                      'extern volatile bool esp_weapon_enabled;\n'
                      'extern volatile bool esp_weapon_icon_enabled;\n'
                      'extern volatile bool esp_screenshot_safe;\n'
                      'extern volatile float esp_tp_distance;')
        open(gui, 'w', encoding='utf-8', newline='').write(t)
        print('hotfixed clickgui.cpp')

# imgui_menu_view.mm: secure-view category + ImVec2 conversion.
mview = 'Notes/esp/gui/imgui_menu_view.mm'
if os.path.exists(mview):
    t = open(mview, encoding='utf-8').read()
    if '#import "UIView+SecureView.h"' not in t:
        t = t.replace('#import <QuartzCore/CAMetalLayer.h>',
                      '#import <QuartzCore/CAMetalLayer.h>\n#import "UIView+SecureView.h"')
        t = t.replace('io.DisplaySize = frame.size;',
                      'io.DisplaySize = ImVec2(frame.size.width, frame.size.height);')
        open(mview, 'w', encoding='utf-8', newline='').write(t)
        print('hotfixed imgui_menu_view.mm')
print('unpacked', len(tree), 'files')
