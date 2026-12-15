import glob
import json
import os

# The GitHub editor appends a trailing newline to every committed file; the
# parts are slices of a single-line JSON, so those newlines are not content.
blob = ''.join(open(f, encoding='utf-8').read().rstrip('\n')
               for f in sorted(glob.glob('tree.part-*')))
tree = json.loads(blob)
for path, content in tree.items():
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(content)
print('unpacked', len(tree), 'files')
