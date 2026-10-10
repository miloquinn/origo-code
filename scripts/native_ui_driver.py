"""Exercise the native workspace on a disposable HarmonyOS emulator.

Run after installing the debug HAP: python scripts/native-ui-smoke.py --device 127.0.0.1:5555
The test creates one uniquely named file in the app's internal workspace.
"""
import argparse
import json
import re
import shlex
import shutil
import subprocess
import time
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--device', required=True)
parser.add_argument('--hdc', default=shutil.which('hdc'))
parser.add_argument('--output', default='entry/build/native-ui-review')
parser.add_argument('--wide', action='store_true')
args = parser.parse_args()
if not args.hdc:
    parser.error('hdc is missing; dot-source env.ps1 first')
output = Path(args.output).resolve()
output.mkdir(parents=True, exist_ok=True)


def hdc(*command):
    result = subprocess.run([args.hdc, '-t', args.device, *command],
                            capture_output=True, encoding='utf-8', errors='replace', timeout=30)
    if result.returncode or '[Fail]' in result.stdout:
        raise RuntimeError(result.stdout + result.stderr)
    return result.stdout


def shell(*command):
    return hdc('shell', shlex.join(map(str, command)))


def nodes():
    shell('uitest', 'dumpLayout', '-p', '/data/local/tmp/origo-review.json')
    hdc('file', 'recv', '/data/local/tmp/origo-review.json', str(output / 'layout.json'))
    result = []

    def walk(node):
        result.append(node.get('attributes', {}))
        for child in node.get('children', []):
            walk(child)

    walk(json.loads((output / 'layout.json').read_text(encoding='utf-8')))
    return result


def find(text=None, kind=None, timeout=8, occurrence=0, control_id=None):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        matches = []
        for node in nodes():
            if ((text is None or node.get('text') == text)
                    and (kind is None or node.get('type') == kind)
                    and (control_id is None or node.get('id') == control_id)):
                if node.get('enabled') == 'true' and node.get('bounds') != '[0,0][0,0]':
                    matches.append(node)
        if matches:
            return matches[occurrence]
        time.sleep(0.25)
    raise AssertionError(f'Visible control missing: {kind} {text}')


def find_id(control_id, timeout=8):
    return find(control_id=control_id, timeout=timeout)


def center(node):
    x1, y1, x2, y2 = map(int, re.findall(r'-?\d+', node['bounds']))
    return (x1 + x2) // 2, (y1 + y2) // 2


def click(text, kind=None):
    shell('uitest', 'uiInput', 'click', *center(find(text, kind)))


def click_id(control_id):
    shell('uitest', 'uiInput', 'click', *center(find_id(control_id)))


def fill(kind, text, occurrence=0):
    target = center(find(kind=kind, occurrence=occurrence))
    if kind == 'Search' and text:
        # Let controlled Search values settle between emulator text commits.
        shell('uitest', 'uiInput', 'inputText', *target, text[0])
        for character in text[1:]:
            shell('uitest', 'uiInput', 'text', character)
    else:
        shell('uitest', 'uiInput', 'inputText', *target, text)
    shell('uitest', 'uiInput', 'keyEvent', 'Back')


def screenshot(name):
    shell('snapshot_display', '-f', '/data/local/tmp/origo-review.jpeg')
    hdc('file', 'recv', '/data/local/tmp/origo-review.jpeg', str(output / (name + '.jpeg')))


def check(name, condition):
    if not condition:
        raise AssertionError(name)
    print('PASS:', name, flush=True)


def wait_editor_text(expected):
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        if find(kind='RichEditor').get('text') == expected:
            return True
        time.sleep(0.15)
    return False
