"""Check tab closing without losing unsaved text on a disposable emulator.

Creates a uniquely named saved file and leaves it available for inspection.
"""
from native_ui_driver import (args, shell, nodes, find, find_id, center, click,
                              click_id, fill, screenshot, check, time, re)


def tab_ids():
    return {n['id'] for n in nodes() if n.get('type') == 'Button'
            and n.get('id', '').startswith('file-tab-')}


def active_close():
    return next(n for n in nodes() if n.get('id', '').startswith('close-file-tab-'))


def close_current():
    click_id(active_close()['id'])


def select_theme(name):
    click_id('workspace-more')
    click('设置', 'MenuItem')
    shell('uitest', 'uiInput', 'click', *center(find(kind='Select')))
    click(name, 'Text')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    find_id('workspace-more')


shell('aa', 'force-stop', 'com.niki.xxcode')
shell('aa', 'start', '-a', 'EntryAbility', '-b', 'com.niki.xxcode')
if any(n.get('text') == '我知道了' for n in nodes()):
    click('我知道了', 'Button')
original_document = find(kind='RichEditor').get('text')
original_tabs = tab_ids()
click_id('new-file-tab')
check('new tab has its own visible close button', len(tab_ids()) == len(original_tabs) + 1)
close_current()
check('closing an empty tab restores the previous document',
      tab_ids() == original_tabs and find(kind='RichEditor').get('text') == original_document)

click_id('new-file-tab')
source = '// unsaved tab close regression\nconst keep = 42;'
fill('RichEditor', source)
unsaved_close = active_close()['id']
screenshot('unsaved-tab-with-close')
close_current()
find('关闭标签', 'Text')
click('取消', 'Text')
check('cancel keeps the unsaved tab and its exact content',
      active_close()['id'] == unsaved_close and find(kind='RichEditor').get('text') == source)
close_current()
click('保存', 'Text')
# The picker is a system extension hosted inside the app's window.
deadline = time.monotonic() + 10
while time.monotonic() < deadline:
    if any(n.get('type') == 'Text' and n.get('text', '').startswith('将文件保存至') for n in nodes()):
        break
    time.sleep(0.2)
check('save-before-close opens the system document picker',
      any(n.get('type') == 'Text' and n.get('text', '').startswith('将文件保存至') for n in nodes()))
shell('uitest', 'uiInput', 'keyEvent', 'Back')
find_id(unsaved_close)
check('cancelling the save picker retains unsaved text', find(kind='RichEditor').get('text') == source)
close_current()
click('不保存', 'Text')
check('discard closes only the requested tab', tab_ids() == original_tabs)

filename = f'tab-close-{int(time.time())}.txt'
if args.wide:
    click('新建', 'Button')
else:
    click_id('workspace-more')
    click('文件操作', 'MenuItem')
    click('新建文件', 'MenuItem')
fill('TextInput', filename)
click('创建', 'Button')
fill('RichEditor', source)
saved_tab = active_close()['id'].replace('close-', '', 1)
close_current()
click('保存', 'Text')
find_id('workspace-more')
check('save-before-close removes the saved tab', saved_tab not in tab_ids())
if not args.wide:
    click('文件', 'Column')
fill('Search', filename)
click(filename, 'Text')
check('closing preserves the saved file and its contents', find(kind='RichEditor').get('text') == source)

# Closing a background tab from its context menu must save that tab's text.
background_source = source + '\n// background save'
shell('uitest', 'uiInput', 'click', *center(find(kind='RichEditor')))
shell('uitest', 'uiInput', 'keyEvent', 2072, 2082)  # Ctrl+End
shell('uitest', 'uiInput', 'text', '\n// background save')
if any('inputmethod' in n.get('bundleName', '') for n in nodes()):
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
check('background edit has the intended content before closing', find(kind='RichEditor').get('text') == background_source)
background_tab = active_close()['id'].replace('close-', '', 1)
click_id('new-file-tab')
foreground_source = '// current tab must not be saved over the other file'
fill('RichEditor', foreground_source)
foreground_close = active_close()['id']
shell('uitest', 'uiInput', 'longClick', *center(find_id(background_tab)))
click('关闭标签', 'Text')
click('保存', 'Text')
check('context close saves the background tab and keeps the active tab',
      background_tab not in tab_ids() and active_close()['id'] == foreground_close
      and find(kind='RichEditor').get('text') == foreground_source)
close_current()
click('不保存', 'Text')
if not args.wide:
    click('文件', 'Column')
# The file-name filter is preserved when switching back from the editor.
click(filename, 'Text')
check('background save writes the intended document', find(kind='RichEditor').get('text') == background_source)

# Inspect close affordances in both themes, then restore the user's setting.
click_id('workspace-more')
click('设置', 'MenuItem')
original_theme = find(kind='Select').get('text')
shell('uitest', 'uiInput', 'keyEvent', 'Back')
try:
    for theme, suffix in [('鸿蒙浅色', 'light'), ('鸿蒙深色', 'dark')]:
        select_theme(theme)
        close = active_close()
        left, top, right, bottom = map(int, re.findall(r'-?\d+', close['bounds']))
        check(f'{suffix}: close button retains a square native touch target', right - left == bottom - top > 0)
        screenshot(f'file-tabs-{suffix}')
finally:
    select_theme(original_theme)
close_current()
if original_document == '' and len(tab_ids()) == 1:
    final_tab = active_close()['id']
    close_current()
    check('closing the final tab leaves a fresh empty editor',
          len(tab_ids()) == 1 and active_close()['id'] != final_tab
          and find(kind='RichEditor').get('text') == '')
print('Native file-tab checks complete. Saved file:', filename, flush=True)
