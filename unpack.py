import glob
import json
import os
import shutil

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

# HUD gesture tuning: centre check in the HID coordinate space (portrait
# normalised), longer tap window, 3-finger taps allowed over the menu, and a
# debug notification for every completed touch sequence.
hud = 'Notes/sources/HUDApp.mm'
if os.path.exists(hud):
    t = open(hud, encoding='utf-8').read()
    if 'MIN(screen.width, screen.height)' not in t:
        t = t.replace(
            'BOOL nearCenter = hypot(center.x - screen.width / 2.0, center.y - screen.height / 2.0) < 140.0;',
            'CGFloat sw = MIN(screen.width, screen.height), sh = MAX(screen.width, screen.height);\n'
            '    BOOL nearCenter = hypot(center.x - sw / 2.0, center.y - sh / 2.0) < 160.0;')
    t = t.replace('start - sLastTapEnd < kPWDoubleTapInterval', 'start - sLastTapEnd < 0.9')
    t = t.replace('kPWFingersTogether = 0.15;', 'kPWFingersTogether = 0.4;')
    t = t.replace('|| PWPointIsInMenu(point)) {', '|| (sGestureFingers < 3 && PWPointIsInMenu(point))) {')
    # one debug post per completed sequence, carrying fingers + validity
    t = t.replace('    [[NSNotificationCenter defaultCenter] postNotificationName:@"PWTapDebug" object:nil userInfo:@{@"count": @(sTapCount)}];\n', '')
    t = t.replace('    if (sGestureValid && sGestureFingers == 3 && now - sGestureStart < kPWTapMaxDuration) {',
                  '    [[NSNotificationCenter defaultCenter] postNotificationName:@"PWTapDebug" object:nil userInfo:'
                  '@{@"count": @(sTapCount), @"fingers": @(sGestureFingers), '
                  '@"ok": @(sGestureValid && now - sGestureStart < kPWTapMaxDuration)}];\n'
                  '    if (sGestureValid && sGestureFingers == 3 && now - sGestureStart < kPWTapMaxDuration) {')
    open(hud, 'w', encoding='utf-8', newline='').write(t)

# Integration files kept outside the tree so they can be updated without
# re-uploading it: overrides/<path> -> Notes/<path>.
if os.path.isdir('overrides'):
    for root, dirs, files in os.walk('overrides'):
        for f in files:
            src = os.path.join(root, f)
            rel = os.path.relpath(src, 'overrides')
            dst = os.path.join('Notes', rel)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copyfile(src, dst)
            print('override', rel)

print('unpacked', len(tree), 'files')
