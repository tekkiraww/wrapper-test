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

for path, content in tree.items():
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    if path.endswith(('.m', '.mm')):
        content = CONFIG + content
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(content)
print('unpacked', len(tree), 'files')
