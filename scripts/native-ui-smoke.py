"""Regression checks for a disposable HarmonyOS development emulator."""
from native_ui_driver import find_id, click_id, args, shell, nodes, find, center, click, fill, screenshot, check, wait_editor_text, time, re


def check_section_title(title):
    _, top, _, bottom = map(int, re.findall(r'-?\d+', find(kind='TitleBar')['bounds']))
    check(f'native title follows the {title} section', top <= center(find(title, 'Text'))[1] <= bottom)


def wait_save_state(expected):
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        if any(n.get('type') == 'Text' and n.get('text', '').split(' · ')[-1] == expected for n in nodes()):
            return True
        time.sleep(0.15)
    return False


shell('aa', 'force-stop', 'com.niki.xxcode')
shell('aa', 'start', '-a', 'EntryAbility', '-b', 'com.niki.xxcode')
if any(n.get('text') == '我知道了' for n in nodes()):
    click('我知道了', 'Button')
find_id('workspace-more')
_, header_top, _, header_bottom = map(int, re.findall(r'-?\d+', find(kind='TitleBar')['bounds']))
for control_id in ('workspace-save', 'workspace-run', 'workspace-more'):
    action = find_id(control_id)
    check(f'{control_id} is an icon in the native title bar',
          action.get('text') == '' and header_top <= center(action)[1] <= header_bottom)
check('editor has no duplicate text action row', not any(
    n.get('type') == 'Button' and n.get('text') in ('文件', '保存', '运行', '更多') for n in nodes()))
check('editor has no separate preview controls', not any(
    n.get('type') == 'Button' and n.get('text') in ('预览', '返回编辑') for n in nodes()))
check_section_title('编辑')
check('workspace uses its section title without the app subtitle',
      not any(n.get('text') == 'origo-code' for n in nodes()))
if not args.wide:
    find('设置', 'Column')
screenshot('workspace')
click_id('workspace-more')
check('menu has no code-preview mode', not any(
    n.get('text') in ('只读高亮预览', '返回编辑') for n in nodes()))
click('文件操作', 'MenuItem')
click('新建文件', 'MenuItem')
filename = f'native-smoke-{int(time.time())}.js'
fill('TextInput', filename)
click('创建', 'Button')
find(filename, 'Text')
source = "console.log('ORIGO_NATIVE_OK');\nconsole.log(6 * 7);"
fill('RichEditor', source)
check('dismissing the keyboard keeps the editor document visible', find(kind='RichEditor').get('text') == source)
check('native text input updates modified state', wait_save_state('未保存'))
click_id('workspace-save')
check('save clears modified state', wait_save_state('已保存'))
click_id('workspace-run')
deadline = time.monotonic() + 15
while time.monotonic() < deadline:
    if any(n.get('text') == '[Log] ORIGO_NATIVE_OK' for n in nodes()):
        break
    time.sleep(0.25)
check('local JavaScript output reaches the console', any(n.get('text') == '[Log] ORIGO_NATIVE_OK' for n in nodes()))
check('local JavaScript evaluates arithmetic', any(n.get('text') == '[Log] 42' for n in nodes()))
screenshot('console')
if not args.wide:
    check_section_title('控制台')
if args.wide:
    click('收起', 'Button')
else:
    click('编辑', 'Column')
check('returning from console preserves the document', find(kind='RichEditor').get('text') == source)
screenshot('reading')
# uiInput text commits through the input method, unlike full-content replacement.
shell('uitest', 'uiInput', 'click', *center(find(kind='RichEditor')))
shell('uitest', 'uiInput', 'keyEvent', 2072, 2082)  # Ctrl+End
suffix = '\n// 元代码  '
shell('uitest', 'uiInput', 'text', suffix)
shell('uitest', 'uiInput', 'keyEvent', 'Back')
check('Chinese insertion remains visible after dismissing the keyboard', wait_editor_text(source + suffix))
shell('uitest', 'uiInput', 'click', *center(find(kind='RichEditor')))
shell('uitest', 'uiInput', 'keyEvent', 2072, 2042)  # Ctrl+Z
shell('uitest', 'uiInput', 'keyEvent', 'Back')
check('undo survives highlighting and keyboard dismissal', wait_editor_text(source))
shell('uitest', 'uiInput', 'click', *center(find(kind='RichEditor')))
shell('uitest', 'uiInput', 'keyEvent', 2072, 2041)  # Ctrl+Y
check('redo restores the native edit', wait_editor_text(source + suffix))
shell('uitest', 'uiInput', 'keyEvent', 'Back')
click_id('workspace-more')
click('扩展命令', 'MenuItem')
click('删除行尾空格', 'MenuItem')
source += suffix.rstrip(' ')
check('extension command updates the rendered editor', wait_editor_text(source))
click_id('workspace-save')
check('saving the extension edit clears modified state', wait_save_state('已保存'))
screenshot('live-highlight')
click_id('workspace-more')
click('查找与替换', 'MenuItem')
# The wide layout also contains the file-name Search on the left.
fill('Search', 'console', occurrence=-1)
click('查找', 'Button')
check('current-file search finds both occurrences', any(n.get('text') == '1 / 2' for n in nodes()))
click('完成', 'Button')
click_id('workspace-more')
click('设置', 'MenuItem')
find('界面主题', 'Text')
screenshot('settings')
check('native settings opens', True)
shell('uitest', 'uiInput', 'keyEvent', 'Back')
find_id('workspace-more')
check('settings returns to the workspace', find(kind='RichEditor').get('text') == source)
if not args.wide:
    click('设置', 'Column')
    check_section_title('设置')
    find('界面主题', 'Text')
    screenshot('settings-tab')
    line_numbers = find(kind='Toggle')
    initial_line_numbers = line_numbers.get('checked') == 'true'
    shell('uitest', 'uiInput', 'click', *center(line_numbers))
    click('编辑', 'Column')
    check_section_title('编辑')
    check('settings tab preserves the edited document', find(kind='RichEditor').get('text') == source)
    gutter = '\n'.join(str(line) for line in range(1, source.count('\n') + 2))
    check('settings tab immediately applies line-number changes',
          any(n.get('text') == gutter for n in nodes()) != initial_line_numbers)
    click('设置', 'Column')
    shell('uitest', 'uiInput', 'click', *center(find(kind='Toggle')))
    click('编辑', 'Column')
if not args.wide:
    click('文件', 'Column')
    check_section_title('文件')
fill('Search', filename)
find(filename, 'Text')
screenshot('files')
click(filename, 'Text')
check('reopening a saved file preserves its content', find(kind='RichEditor').get('text') == source)
# Run again after returning to the editor: the console must reopen each time.
click_id('workspace-run')
find('[Log] ORIGO_NATIVE_OK', 'Text', timeout=15)
check('repeated runs reopen the console', True)
if args.wide:
    click('收起', 'Button')
else:
    click('编辑', 'Column')
print('Native workspace smoke test complete. File:', filename)
