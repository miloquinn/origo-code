"""Install SDK packages and exercise real C/WASM on a disposable emulator."""
import subprocess
import shutil
import os
import re
from pathlib import Path
from native_ui_driver import (args, shell, nodes, find, find_id, click, click_id,
                              fill, screenshot, check, time, wait_editor_text, output, center)


def seed(path):
    result = subprocess.run([args.hdc, '-t', args.device, 'file', 'send', '-b',
        'com.niki.xxcode', path.name, '/data/storage/el2/base/haps/entry/files/codes'],
        cwd=path.parent, capture_output=True, text=True, timeout=30)
    check('seed ' + path.name, result.returncode == 0 and '[Fail]' not in result.stdout)


def restart():
    shell('aa', 'force-stop', 'com.niki.xxcode')
    shell('aa', 'start', '-a', 'EntryAbility', '-b', 'com.niki.xxcode')
    if any(n.get('text') == '我知道了' for n in nodes()):
        click('我知道了', 'Button')
    find_id('workspace-more')


def editor():
    if not args.wide:
        click('编辑', 'Column')
    find_id('workspace-more')


def menu(text):
    editor()
    time.sleep(0.4)
    click_id('workspace-more')
    try:
        find(text, 'MenuItem', timeout=2)
    except AssertionError:
        click_id('workspace-more')
    click(text, 'MenuItem')


def screen_bounds(layout):
    windows = [list(map(int, re.findall(r'-?\d+', n['bounds'])))
               for n in layout if n.get('type') in ('WindowScene', 'Window', 'Root', '')
               and n.get('bounds') and n['bounds'] != '[0,0][0,0]']
    return [0, 0, max(b[2] for b in windows), max(b[3] for b in windows)]


def visible_id(control):
    for _ in range(6):
        layout = nodes()
        node = next((n for n in layout if n.get('id') == control and n.get('bounds') != '[0,0][0,0]'), None)
        x, y = center(node) if node else (0, 0)
        bounds = screen_bounds(layout)
        if 90 < y < bounds[3] - 100:
            shell('uitest', 'uiInput', 'click', x, y)
            return
        shell('uitest', 'uiInput', 'swipe', bounds[2] // 2, bounds[3] - 200,
              bounds[2] // 2, 220, 450)
    raise AssertionError('Cannot scroll to ' + control)


def install(filename, plugin_id):
    menu('插件管理')
    click_id('segment-tab-2')
    visible_id('plugin-package-' + filename)
    find_id('plugins-install', timeout=30)
    visible_id('plugins-install')
    check('explicit install completes: ' + plugin_id,
          '已安装' in find_id('plugins-message', timeout=30).get('text', ''))
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    find_id('workspace-more')


def result(expected, timeout=90):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        texts = [n.get('text', '') for n in nodes()]
        done = next((t for t in texts if 'Execution completed in' in t), None)
        if done:
            check('plugin execution completes successfully: ' + done, 'Exit Code: 0)' in done)
            for value in expected:
                check('plugin output: ' + value, any(value in t for t in texts))
            return
        time.sleep(0.3)
    raise AssertionError('Plugin execution did not complete: ' + str(texts))


def export_file(filename):
    click_id('artifact-export-' + filename)
    find(kind='TextInput', text=filename)
    if any(n.get('id') == 'Download' for n in nodes()):
        click_id('Download')
        time.sleep(0.5)
    # System save picker uses an icon-only confirmation in its top row.
    field_y = center(find(kind='TextInput', text=filename))[1]
    controls = [n for n in nodes() if n.get('type') == 'Column'
                and n.get('clickable') == 'true' and 100 < center(n)[1] < field_y]
    confirm = max(controls, key=lambda n: center(n)[0])
    shell('uitest', 'uiInput', 'click', *center(confirm))
    find(text=filename + ' 已导出', timeout=15)
    check('system picker exports the generated file', True)



def main():
    restart()
    for name, target in [('community.hello-1.0.0.origo-plugin', 'ui-hello.origo-plugin'),
                         ('community.c-wasm-1.1.0.origo-plugin', 'ui-c-wasm.origo-plugin')]:
        fixture = output / target
        shutil.copyfile(Path('build/plugins', name), fixture)
        seed(fixture)
    filename = 'plugin' + str(time.time_ns() % 100000000) + '.c'
    source = '#include <stdio.h>\nint main(void) { printf("NATIVE_C_OK %d\\n", 6 * 7); return 0; }\n'
    fixture = output / filename
    fixture.write_text(source, encoding='utf-8', newline='\n')
    seed(fixture)
    restart()
    if os.environ.get('ORIGO_PLUGIN_FOCUS') != 'c':
        install('ui-hello.origo-plugin', 'community.hello')
        menu('扩展命令')
        click('插入插件标记')
        result([])
        editor()
        check('installed command edits the active document', '// ORIGO_PLUGIN_OK' in find(kind='RichEditor').get('text', ''))
        install('ui-c-wasm.origo-plugin', 'community.c-wasm')
    restart()
    if not args.wide:
        click('文件', 'Column')
    fill('Search', filename)
    click(filename, 'Text')
    check('C plugin recognizes the exact source', wait_editor_text(source))
    # Standard preset uses the plugin's recommended 60 second compilation limit.
    menu('运行配置')
    shell('uitest', 'uiInput', 'click', *center(find(kind='Select', occurrence=1)))
    click('标准')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    find_id('workspace-more')
    click_id('workspace-run')
    result(['NATIVE_C_OK 42'])
    screenshot('c-plugin-run')
    menu('构建 / 打包')
    result(['已生成'])
    menu('导出编译产物')
    find_id('artifact-export-' + filename[:-2] + '.wasm')
    screenshot('c-plugin-artifact')
    export_file(filename[:-2] + '.wasm')
    screenshot('c-plugin-exported')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    menu('插件管理')
    visible_id('plugin-toggle-community.hello')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    menu('扩展命令')
    check('disabled plugin command disappears', not any(n.get('text') == '插入插件标记' for n in nodes()))
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    menu('插件管理')
    visible_id('plugin-toggle-community.hello')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    menu('扩展命令')
    find(text='插入插件标记')
    check('re-enabled command returns', True)
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    print('Native plugin installation, lifecycle, command, C execution, build and export checks complete.', flush=True)


if __name__ == "__main__":
    main()
