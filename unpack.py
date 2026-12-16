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
pbx_path = 'PASTAWARE.xcodeproj/project.pbxproj'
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
print('unpacked', len(tree), 'files')
