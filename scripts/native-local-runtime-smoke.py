"""Run packaged local runtimes on a disposable HarmonyOS emulator."""
import os
import subprocess
from native_ui_driver import (args, shell, nodes, find, find_id, click, click_id,
                              fill, screenshot, check, time, wait_editor_text, hdc, output, center)


def return_editor():
    if not args.wide:
        click('编辑', 'Column')
    find_id('workspace-more')


def create_file(extension, source):
    # Seed exact source files independently of the emulator IME's punctuation
    # rewriting. Native input and undo are covered by native-ui-smoke.py.
    filename = f'lr-{time.time_ns() % 100000000}.{extension}'
    fixture = output / filename
    fixture.write_text(source, encoding='utf-8', newline='\n')
    sent = subprocess.run([args.hdc, '-t', args.device, 'file', 'send', '-b',
        'com.niki.xxcode', fixture.name, '/data/storage/el2/base/haps/entry/files/codes'],
        cwd=fixture.parent, capture_output=True, text=True, timeout=30)
    check('seed local runtime source', sent.returncode == 0 and '[Fail]' not in sent.stdout)
    shell('aa', 'force-stop', 'com.niki.xxcode')
    shell('aa', 'start', '-a', 'EntryAbility', '-b', 'com.niki.xxcode')
    find_id('workspace-more')
    if not args.wide:
        click('文件', 'Column')
    fill('Search', filename)
    click(filename, 'Text')
    check('runtime receives the exact test source', wait_editor_text(source))


def run(expected, exit_code=0, timeout=25):
    click_id('workspace-run')
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        texts = [n.get('text', '') for n in nodes()]
        completion = next((t for t in texts if 'Execution completed in' in t), None)
        if completion:
            check(f'local execution exits with {exit_code}: {completion}', f'Exit Code: {exit_code})' in completion)
            for value in expected:
                check(f'local output: {value}', any(value in text for text in texts))
            return
        errors = [t for t in texts if t.startswith('[Error]')]
        if errors and not any('正在运行' in t for t in texts):
            raise AssertionError(str(errors))
        time.sleep(0.2)
    raise AssertionError('Local runtime did not complete: ' + str(texts))


def configure(stdin='', run_args='', timeout_ms=15000):
    return_editor()
    click_id('workspace-more')
    click('运行配置', 'MenuItem')
    def replace(kind, value, occurrence=0):
        # inputText inserts at the caret on these emulators; explicitly select
        # and delete the old value before committing replacement text.
        shell('uitest', 'uiInput', 'click', *center(find(kind=kind, occurrence=occurrence)))
        shell('uitest', 'uiInput', 'keyEvent', '2072', '2017')  # Ctrl+A
        shell('uitest', 'uiInput', 'keyEvent', '2055')  # Backspace
        for character in value:
            # Let controlled values settle between emulator IME commits.
            shell('uitest', 'uiInput', 'text', character)
            time.sleep(0.2)
        if any('inputmethod' in n.get('bundleName', '') for n in nodes()):
            shell('uitest', 'uiInput', 'keyEvent', 'Back')
        check(f'run configuration {kind} receives exact text',
              find(kind=kind, occurrence=occurrence).get('text') == value)
    replace('TextInput', run_args)
    replace('TextInput', str(timeout_ms), occurrence=1)
    replace('TextArea', stdin)
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    find_id('workspace-more')


def main():
    shell('aa', 'force-stop', 'com.niki.xxcode')
    shell('aa', 'start', '-a', 'EntryAbility', '-b', 'com.niki.xxcode')
    if any(n.get('text') == '我知道了' for n in nodes()):
        click('我知道了', 'Button')
    find_id('workspace-more')
    if os.environ.get('ORIGO_LOCAL_RUNTIME_FOCUS') != 'remaining':
        configure()
        create_file('js', "console.log('LOCAL_JS_OK', 6 * 7);")
        run(['[Log] LOCAL_JS_OK 42'])
        create_file('ts', "interface Point { x: number }; const p: Point = { x: 42 }; console.log('LOCAL_TS_OK', p.x);")
        run(['[Log] LOCAL_TS_OK 42'])
        create_file('py', "import math, json\nprint('LOCAL_PY_OK', math.factorial(5))\nprint(json.dumps({'中文': 42}, ensure_ascii=False))")
        run(['LOCAL_PY_OK 120', '中文'])
        screenshot('python-local-output')
        create_file('py', "raise ValueError('LOCAL_PY_ERROR')")
        run(['LOCAL_PY_ERROR'], exit_code=1)
        create_file('js', "throw new Error('LOCAL_JS_ERROR')")
        run(['LOCAL_JS_ERROR'], exit_code=1)
        create_file('js', "console.log(typeof globalThis.oldRun); globalThis.oldRun = 42;")
        run(['[Log] undefined'])
        return_editor()
        run(['[Log] undefined'])
    create_file('py', "import sys\nprint('LOCAL_INPUT', input())\nprint('LOCAL_ARGS', '|'.join(sys.argv[1:]))")
    configure('元代码\n', 'first second')
    run(['LOCAL_INPUT 元代码', 'LOCAL_ARGS first|second'])
    configure()
    create_file('js', "try { await fetch('https://emkc.org/api/v2/piston/runtimes'); console.log('NETWORK_ALLOWED'); } catch (_) { console.log('NETWORK_BLOCKED'); }")
    run(['[Log] NETWORK_BLOCKED'])
    create_file('js', 'while (true) {}')
    configure(timeout_ms=1000)
    run(['执行超时'], exit_code=124)
    create_file('py', 'while True:\n    pass')
    configure(timeout_ms=10000)
    run(['Python 已就绪', '执行超时'], exit_code=124)
    configure()
    create_file('js', "console.log('AFTER_TIMEOUT_OK');")
    run(['[Log] AFTER_TIMEOUT_OK'])
    return_editor()
    print('Local runtime checks complete.', flush=True)


if __name__ == "__main__":
    main()
