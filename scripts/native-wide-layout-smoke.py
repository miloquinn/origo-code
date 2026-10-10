"""Check wide workspace layout and panel controls on a disposable HarmonyOS emulator."""
from native_ui_driver import (args, shell, nodes, find, find_id, click, click_id, fill,
                              center, screenshot, check, wait_editor_text, time, re)


def bounds(control_id):
    return tuple(map(int, re.findall(r'-?\d+', find_id(control_id)['bounds'])))


def visible(control_id):
    if control_id == 'wide-file-panel':
        # Native SideBarContainer retains its offscreen subtree after the closing transition.
        matching = [n for n in nodes() if n.get('id') == control_id]
        if not matching:
            return False
        left, _, right, _ = tuple(map(int, re.findall(r'-?\d+', matching[0]['bounds'])))
        return right > bounds('wide-workspace-rail')[2] and left >= bounds('wide-workspace-rail')[2]
    return any(n.get('id') == control_id and n.get('visible') == 'true'
               and n.get('bounds') != '[0,0][0,0]' for n in nodes())


shell('aa', 'force-stop', 'com.niki.xxcode')
shell('aa', 'start', '-a', 'EntryAbility', '-b', 'com.niki.xxcode')
if any(n.get('text') == '开始编写' for n in nodes()):
    click('开始编写', 'Button')
if any(n.get('text') == '我知道了' for n in nodes()):
    click('我知道了', 'Button')
find_id('wide-workspace-rail')
if not visible('wide-file-panel'):
    click_id('wide-toggle-files')
check('wide workspace has a file pane and editable document',
      visible('wide-file-panel') and find(kind='RichEditor') is not None)
files_initial = bounds('wide-file-panel')
editor_initial = bounds('wide-editor-panel')
divider_x = (files_initial[2] + editor_initial[0]) // 2
divider_y = (files_initial[1] + files_initial[3]) // 2
shell('uitest', 'uiInput', 'drag', divider_x, divider_y, divider_x + 60, divider_y)
time.sleep(0.3)
files_resized = bounds('wide-file-panel')
check('native divider resizes the file pane',
      files_resized[2] - files_resized[0] > files_initial[2] - files_initial[0])
editor_initial = bounds('wide-editor-panel')
source_initial = find(kind='RichEditor').get('text')
click_id('wide-toggle-files')
time.sleep(0.5)  # Wait for the native sidebar transition before measuring reclaimed space.
editor_expanded = bounds('wide-editor-panel')
check('hiding files expands the editor without losing its document',
      editor_expanded[2] - editor_expanded[0] > editor_initial[2] - editor_initial[0]
      and find(kind='RichEditor').get('text') == source_initial)
check('file navigation indicator follows the collapsed panel',
      find_id('wide-toggle-files').get('backgroundColor') == '#00000000')
click_id('wide-toggle-files')
time.sleep(0.5)
find_id('wide-file-panel')
if visible('wide-console-panel'):
    click_id('wide-toggle-console')
click_id('wide-toggle-console')
find_id('wide-console-panel')
editor = bounds('wide-editor-panel')
console = bounds('wide-console-panel')
check('console docks below the editor without overlapping it',
      editor[3] <= console[1] and editor[0] == console[0] and editor[2] == console[2])
check('console navigation indicator follows the expanded panel',
      find_id('wide-toggle-console').get('backgroundColor') != '#00000000')
click_id('wide-toggle-console')
check('console can be reopened without running code', not visible('wide-console-panel'))

click('新建', 'Button')
filename = f'wide-layout-{int(time.time())}.js'
fill('TextInput', filename)
click('创建', 'Button')
find(filename, 'Text')
source = "const message = '元代码';\nconsole.log(message, 42);"
fill('RichEditor', source)
check('wide editor preserves highlighted code after keyboard dismissal', wait_editor_text(source))
click_id('workspace-save')
click_id('workspace-run')
find('[Log] 元代码 42', 'Text', timeout=15)
check('wide console displays output beside the document',
      visible('wide-console-panel') and find(kind='RichEditor').get('text') == source)
fill('Search', filename)
# The file list and active file tab both show the same name; use the leftmost match.
matches = [n for n in nodes() if n.get('type') == 'Text' and n.get('text') == filename]
file_node = min(matches, key=lambda n: center(n)[0])
shell('uitest', 'uiInput', 'click', *center(file_node))
check('selecting a file leaves the wide console open', visible('wide-console-panel'))
screenshot('wide-light-console')
click_id('wide-open-settings')
find('界面主题', 'Text')
shell('uitest', 'uiInput', 'click', *center(find(kind='Select')))
click('鸿蒙深色', 'Text')
shell('uitest', 'uiInput', 'keyEvent', 'Back')
find_id('wide-workspace-rail')
check('wide dark theme keeps native panels and document available',
      find(kind='RichEditor').get('backgroundColor') == '#FF0D0D0D'
      and find(kind='RichEditor').get('text') == source and visible('wide-console-panel'))
screenshot('wide-dark-console')
click_id('wide-open-settings')
find('界面主题', 'Text')
shell('uitest', 'uiInput', 'click', *center(find(kind='Select')))
click('鸿蒙浅色', 'Text')
shell('uitest', 'uiInput', 'keyEvent', 'Back')
find_id('wide-workspace-rail')
check('wide light theme restores a readable code surface',
      find(kind='RichEditor').get('backgroundColor') == '#FFFFFFFF')
click_id('wide-toggle-console')
screenshot('wide-light-editor')
print('Wide workspace checks complete.', flush=True)
