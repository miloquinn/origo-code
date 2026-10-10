"""Check page-specific native header actions on a disposable development emulator."""
from native_ui_driver import args, shell, nodes, find, center, click, click_id, screenshot, check, time, re


EDITOR = {'workspace-save', 'workspace-run', 'workspace-more'}
FILES = {'workspace-open', 'workspace-new'}
CONSOLE = {'console-copy', 'console-clear'}
ALL_ACTIONS = EDITOR | FILES | CONSOLE | {'console-history'}


def header_actions(title, expected, optional=()):
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        layout = nodes()
        header = next(n for n in layout if n.get('type') == 'TitleBar')
        _, top, _, bottom = map(int, re.findall(r'-?\d+', header['bounds']))
        visible = [n for n in layout if n.get('bounds') != '[0,0][0,0]'
                   and top <= center(n)[1] <= bottom]
        actions = {n.get('id') for n in visible} & ALL_ACTIONS
        if actions >= expected and actions <= expected | set(optional):
            check(f'{title} has its own native title', any(n.get('text') == title for n in visible))
            check(f'{title} only shows its own header actions', True)
            return layout
        time.sleep(0.2)
    raise AssertionError(f'{title}: expected {expected}, actual {actions}')


shell('aa', 'force-stop', 'com.niki.xxcode')
shell('aa', 'start', '-a', 'EntryAbility', '-b', 'com.niki.xxcode')
if any(n.get('text') == '我知道了' for n in nodes()):
    click('我知道了', 'Button')
original_document = find(kind='RichEditor').get('text')
header_actions('编辑', EDITOR)
screenshot('editor-header')

if args.wide:
    click_id('wide-open-settings')
    header_actions('设置', set())
    screenshot('settings-header')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    header_actions('编辑', EDITOR)
else:
    for round_index in range(2):
        click('文件', 'Column')
        layout = header_actions('文件', FILES)
        check('files has no duplicate body action row', not any(
            n.get('type') == 'Button' and n.get('text') in ('打开', '新建') for n in layout))
        screenshot('files-header')
        click_id('workspace-new')
        find('新建文件', 'Text')
        click('取消', 'Button')
        header_actions('文件', FILES)

        click('控制台', 'Column')
        layout = header_actions('控制台', CONSOLE, {'console-history'})
        check('console has no duplicate body action row', not any(
            n.get('type') == 'Button' and n.get('text') in ('复制', '清空', '历史') for n in layout))
        screenshot('console-header')

        click('设置', 'Column')
        layout = header_actions('设置', set())
        if round_index == 0:
            title_bar = next(n for n in layout if n.get('type') == 'TitleBar')
            settings_list = next(n for n in layout if n.get('type') == 'List')
            theme_label = next(n for n in layout if n.get('text') == '界面主题')
            _, _, _, header_bottom = map(int, re.findall(r'-?\d+', title_bar['bounds']))
            _, list_top, _, _ = map(int, re.findall(r'-?\d+', settings_list['bounds']))
            check('settings scroll viewport extends behind the native glass title', list_top < header_bottom)
            check('initial settings content stays below the title', center(theme_label)[1] > header_bottom)
        screenshot('settings-header')
        click('编辑', 'Column')
        header_actions('编辑', EDITOR)
        check('page changes preserve the editor document', find(kind='RichEditor').get('text') == original_document)

print('Native page action checks complete.', flush=True)
