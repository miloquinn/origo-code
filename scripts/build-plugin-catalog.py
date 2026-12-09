#!/usr/bin/env python3
"""Package official plugins and emit plugins/catalog.json with exact SHA-256 and byte sizes."""
import hashlib
import json
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD_PLUGINS = ROOT / 'build' / 'plugins'
CATALOG_PATH = ROOT / 'plugins' / 'catalog.json'
RELEASE_BASE = 'https://github.com/miloquinn/origo-code/releases/download/plugins-v1'
CDN_RAW_PLUGINS = [
    # Plugins small enough or also mirrored via GitHub Releases
]

PLUGIN_SPECS = [
    {
        'dir': ROOT / 'examples' / 'plugins' / 'c-wasm',
        'category': '编译器 / 语言',
        'languages': ['c', 'cpp'],
        'build_script': ROOT / 'scripts' / 'build-c-plugin.py',
    },
    {
        'dir': ROOT / 'examples' / 'plugins' / 'json-tools',
        'category': '效率工具',
        'languages': ['json'],
    },
    {
        'dir': ROOT / 'examples' / 'plugins' / 'code-stats',
        'category': '效率工具',
        'languages': [],
    },
    {
        'dir': ROOT / 'examples' / 'plugins' / 'hello-world',
        'category': '开发示例',
        'languages': [],
    },
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open('rb') as f:
        while True:
            chunk = f.read(1048576)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    BUILD_PLUGINS.mkdir(parents=True, exist_ok=True)
    CATALOG_PATH.parent.mkdir(parents=True, exist_ok=True)

    entries = []
    for spec in PLUGIN_SPECS:
        manifest_path = spec['dir'] / 'manifest.json'
        manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
        filename = f"{manifest['id']}-{manifest['version']}.origo-plugin"
        out_path = BUILD_PLUGINS / filename

        if 'build_script' in spec:
            if not out_path.exists():
                subprocess.run([sys.executable, str(spec['build_script'])], check=True)
        else:
            subprocess.run([
                sys.executable,
                str(ROOT / 'scripts' / 'package-plugin.py'),
                str(spec['dir']),
                str(out_path),
            ], check=True)

        size = out_path.stat().st_size
        digest = sha256_file(out_path)
        entries.append({
            'id': manifest['id'],
            'name': manifest['name'],
            'publisher': manifest['publisher'],
            'version': manifest['version'],
            'description': manifest['description'],
            'category': spec['category'],
            'apiVersion': manifest['apiVersion'],
            'bytes': size,
            'sha256': digest,
            'downloadUrls': [
                f'{RELEASE_BASE}/{filename}',
            ],
            'capabilities': manifest.get('capabilities', []),
            'languages': spec.get('languages', []),
            'homepage': 'https://github.com/miloquinn/origo-code',
        })

    catalog = {
        'formatVersion': 1,
        'updatedAt': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'plugins': entries,
    }
    CATALOG_PATH.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Generated {CATALOG_PATH} with {len(entries)} plugins.')


if __name__ == '__main__':
    main()
