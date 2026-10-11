"""Build the offline C/WASI example with pinned Clang 22 runtime assets."""
import concurrent.futures
import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import urllib.request

root = Path(__file__).resolve().parents[1]
example = root / 'examples/plugins/c-wasm'
staging = root / 'build/plugins/c-wasm'
lock = json.loads((example / 'toolchain-lock.json').read_text(encoding='utf-8'))


def vendor(item):
    name, receipt = item
    target = staging / 'vendor' / name
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists():
        with urllib.request.urlopen(receipt['url'], timeout=90) as response:
            target.write_bytes(response.read())
    data = target.read_bytes()
    if len(data) != receipt['bytes'] or hashlib.sha256(data).hexdigest() != receipt['sha256']:
        raise RuntimeError(f'C toolchain integrity mismatch: {name}')
    print(f'OK {name}', flush=True)


staging.mkdir(parents=True, exist_ok=True)
for name in ['manifest.json', 'main.js', 'README.md']:
    shutil.copyfile(example / name, staging / name)
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    list(pool.map(vendor, lock.items()))
module_spec = importlib.util.spec_from_file_location('origo_packager', root / 'scripts/package-plugin.py')
packager = importlib.util.module_from_spec(module_spec)
module_spec.loader.exec_module(packager)
version = json.loads((example / 'manifest.json').read_text(encoding='utf-8'))['version']
result = packager.package_plugin(staging, root / f'build/plugins/community.c-wasm-{version}.origo-plugin')
print(f'C plugin ready: {result} ({result.stat().st_size} bytes)', flush=True)
