import json
import os

tree = json.load(open('tree.json', encoding='utf-8'))
for path, content in tree.items():
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(content)
print('unpacked', len(tree), 'files')
