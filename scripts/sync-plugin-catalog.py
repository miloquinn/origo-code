#!/usr/bin/env python3
"""Sync plugins/catalog.json from Obsidian-style plugins/community-plugins.json."""
import argparse
import hashlib
import io
import json
import re
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGISTRY_PATH = ROOT / 'plugins' / 'community-plugins.json'
CATALOG_PATH = ROOT / 'plugins' / 'catalog.json'
OFFICIAL_REPO = 'miloquinn/origo-code'


def validate_registry_entries(entries: list) -> None:
    if not isinstance(entries, list):
        raise ValueError('community-plugins.json must be a JSON array')
    seen_ids = set()
    for idx, entry in enumerate(entries):
        if not isinstance(entry, dict):
            raise ValueError(f'Entry {idx} must be an object')
        pid = entry.get('id', '')
        repo = entry.get('repo', '')
        if not isinstance(pid, str) or not re.fullmatch(r'[a-z0-9]+([.-][a-z0-9]+)+', pid):
            raise ValueError(f'Entry {idx} has invalid id: {pid!r}')
        if pid in seen_ids:
            raise ValueError(f'Duplicate plugin id in community-plugins.json: {pid}')
        seen_ids.add(pid)
        for field in ('name', 'author', 'description', 'category'):
            if not isinstance(entry.get(field), str) or not entry[field].strip():
                raise ValueError(f'Entry {pid} missing non-empty field: {field}')
        if not isinstance(repo, str) or not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repo):
            raise ValueError(f'Entry {pid} has invalid GitHub repo slug: {repo!r}')
        langs = entry.get('languages', [])
        if not isinstance(langs, list) or not all(isinstance(x, str) for x in langs):
            raise ValueError(f'Entry {pid} languages must be string array')


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={'User-Agent': 'origo-code-catalog-sync'})
    with urllib.request.urlopen(req, timeout=20) as resp:
        return json.loads(resp.read().decode('utf-8'))


def download_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={'User-Agent': 'origo-code-catalog-sync'})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read()


def resolve_community_entry(entry: dict) -> dict:
    repo = entry['repo']
    release = fetch_json(f'https://api.github.com/repos/{repo}/releases/latest')
    assets = [a for a in release.get('assets', []) if str(a.get('name', '')).endswith('.origo-plugin')]
    if not assets:
        raise ValueError(f'{repo} latest release contains no .origo-plugin asset')
    asset = next((a for a in assets if entry['id'] in a.get('name', '')), assets[0])
    download_url = asset.get('browser_download_url', '')
    if not download_url.startswith('https://'):
        raise ValueError(f'Invalid asset URL for {repo}: {download_url}')
    raw = download_bytes(download_url)
    with tempfile.NamedTemporaryFile(suffix='.origo-plugin') as tmp:
        tmp.write(raw)
        tmp.flush()
        with zipfile.ZipFile(tmp.name, 'r') as zf:
            manifest = json.loads(zf.read('manifest.json').decode('utf-8'))
    if manifest.get('id') != entry['id']:
        raise ValueError(f"Release manifest id {manifest.get('id')!r} != registry id {entry['id']!r}")
    return {
        'id': manifest['id'],
        'name': entry['name'],
        'publisher': entry['author'],
        'version': manifest['version'],
        'description': entry['description'],
        'category': entry['category'],
        'apiVersion': manifest['apiVersion'],
        'bytes': len(raw),
        'sha256': sha256_bytes(raw),
        'downloadUrls': [download_url],
        'capabilities': manifest.get('capabilities', []),
        'languages': entry.get('languages', []),
        'homepage': f'https://github.com/{repo}',
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Validate community-plugins.json only (no network sync)')
    parser.add_argument('--local', action='store_true', help='Rebuild local official plugins and keep existing entries')
    args = parser.parse_args()

    registry = json.loads(REGISTRY_PATH.read_text(encoding='utf-8'))
    validate_registry_entries(registry)
    print(f'Validated {len(registry)} entries in {REGISTRY_PATH.name}.')
    if args.check:
        return

    if args.local:
        subprocess.run([sys.executable, str(ROOT / 'scripts' / 'build-plugin-catalog.py')], check=True)
    catalog = json.loads(CATALOG_PATH.read_text(encoding='utf-8')) if CATALOG_PATH.exists() else {'plugins': []}
    catalog_by_id = {p['id']: p for p in catalog.get('plugins', [])}

    merged = []
    for entry in registry:
        if entry['repo'] == OFFICIAL_REPO and entry['id'] in catalog_by_id:
            item = dict(catalog_by_id[entry['id']])
            item['name'] = entry['name']
            item['publisher'] = entry['author']
            item['description'] = entry['description']
            item['category'] = entry['category']
            item['languages'] = entry.get('languages', item.get('languages', []))
            merged.append(item)
        elif args.local:
            if entry['id'] in catalog_by_id:
                merged.append(catalog_by_id[entry['id']])
        else:
            merged.append(resolve_community_entry(entry))

    out = {
        'formatVersion': 1,
        'updatedAt': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'plugins': merged,
    }
    CATALOG_PATH.write_text(json.dumps(out, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Synced {CATALOG_PATH} with {len(merged)} plugins.')


if __name__ == '__main__':
    main()
