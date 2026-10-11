"""Vendor pinned offline runtime files; record upstream URLs and SHA-256 hashes."""
import hashlib
import json
import io
from pathlib import Path
import urllib.request
import zipfile

root = Path(__file__).resolve().parents[1] / 'entry/src/main/resources/rawfile/runtime/vendor'
sources = {
    **{f'pyodide/{name}': f'https://cdn.jsdelivr.net/pyodide/v0.27.7/full/{name}'
       for name in ['pyodide.js', 'pyodide.asm.js', 'pyodide.asm.wasm', 'python_stdlib.zip', 'pyodide-lock.json']},
    'pyodide/LICENSE': 'https://raw.githubusercontent.com/pyodide/pyodide/0.27.7/LICENSE',
    'pyodide/PYTHON-LICENSE': 'https://raw.githubusercontent.com/python/cpython/v3.12.7/LICENSE',
    'typescript/typescript.js': 'https://cdn.jsdelivr.net/npm/typescript@5.9.3/lib/typescript.js',
    'typescript/LICENSE.txt': 'https://cdn.jsdelivr.net/npm/typescript@5.9.3/LICENSE.txt',
    'typescript/ThirdPartyNoticeText.txt': 'https://cdn.jsdelivr.net/npm/typescript@5.9.3/ThirdPartyNoticeText.txt',
}
manifest_path = root / 'manifest.json'
previous = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
sources.update({name: receipt['url'] for name, receipt in previous.items()})
manifest = {}
archives = {}
for name, url in sources.items():
    target = root / name
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists():
        receipt = previous.get(name, {})
        if url not in archives:
            with urllib.request.urlopen(url, timeout=90) as response:
                archives[url] = response.read()
        data = archives[url]
        if 'archiveMember' in receipt:
            if hashlib.sha256(data).hexdigest() != receipt['archiveSha256']:
                raise RuntimeError(f'Runtime archive integrity mismatch: {name}')
            with zipfile.ZipFile(io.BytesIO(data)) as archive:
                data = archive.read(receipt['archiveMember'])
        target.write_bytes(data)
    data = target.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    if name in previous and digest != previous[name]['sha256']:
        raise RuntimeError(f'Runtime integrity mismatch: {name}')
    manifest[name] = {**previous.get(name, {}), 'url': url, 'sha256': digest, 'bytes': len(data)}
    print(name, len(data), digest, flush=True)
manifest_path.write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8', newline='\n')
