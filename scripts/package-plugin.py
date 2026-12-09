"""Build a portable .origo-plugin ZIP from a plugin directory (Python 3.10+)."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile


def package_plugin(source: Path, destination: Path) -> Path:
    source = source.resolve()
    destination = destination.resolve()
    temporary = destination.with_name(destination.name + '.tmp')
    manifest = json.loads((source / 'manifest.json').read_text(encoding='utf-8'))
    if (manifest.get('formatVersion') != 1 or manifest.get('apiVersion') != 1
            or manifest.get('runtime') != 'worker-js'):
        raise ValueError('Expected formatVersion=1, apiVersion=1 and runtime=worker-js')
    if not re.fullmatch(r'[a-z0-9]+([.-][a-z0-9]+)+', manifest.get('id', '')):
        raise ValueError('Invalid plugin id')
    main = manifest.get('main', '')
    if not main.endswith('.js') or not (source / main).is_file():
        raise ValueError('main must name an existing .js file')
    files = []
    seen = set()
    for path in sorted(source.rglob('*')):
        if path.is_symlink():
            raise ValueError(f'Symbolic links are not supported: {path}')
        if not path.is_file() or path in (destination, temporary):
            continue
        name = path.relative_to(source).as_posix()
        parts = name.split('/')
        if name == 'manifest.json' or any(p in ('.git', '.github', '.DS_Store', 'node_modules', '__pycache__') for p in parts):
            continue
        if (len(name) > 240 or not re.fullmatch(r'[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*', name)
                or any(p in ('.', '..') or p.endswith('.') for p in parts)
                or name.lower() in seen):
            raise ValueError(f'Unsafe or ambiguous package path: {name}')
        seen.add(name.lower())
        data = path.read_bytes()
        if len(data) > 64 * 1024 * 1024:
            raise ValueError(f'File exceeds 64 MiB: {name}')
        files.append({'path': name, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()})
    if not files or len(files) > 1024 or sum(f['bytes'] for f in files) > 256 * 1024 * 1024:
        raise ValueError('Package must have 1–1024 files and at most 256 MiB expanded data')
    if not any(file['path'] == main for file in files):
        raise ValueError('main must be a safe file inside the packaged source directory')
    manifest['files'] = files
    encoded = (json.dumps(manifest, ensure_ascii=False, indent=2) + '\n').encode('utf-8')
    if len(encoded) > 256 * 1024:
        raise ValueError('Manifest exceeds 256 KiB')
    destination.parent.mkdir(parents=True, exist_ok=True)
    try:
        with zipfile.ZipFile(temporary, 'w', compression=zipfile.ZIP_DEFLATED,
                             compresslevel=6, allowZip64=False) as archive:
            archive.writestr('manifest.json', encoded)
            for file in files:
                archive.writestr(file['path'], (source / file['path']).read_bytes())
        if temporary.stat().st_size > 128 * 1024 * 1024:
            raise ValueError('Compressed package exceeds 128 MiB')
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)
    return destination


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='Directory containing manifest.json and main JS')
    parser.add_argument('output', type=Path, help='Destination .origo-plugin file')
    args = parser.parse_args()
    try:
        result = package_plugin(args.source, args.output)
        print(f'{result} ({result.stat().st_size} bytes)')
    except (OSError, ValueError, zipfile.BadZipFile) as error:
        parser.exit(1, f'Plugin packaging failed: {error}\n')
