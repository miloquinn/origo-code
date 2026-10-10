"""Check live system theme changes on a disposable Huawei HarmonyOS emulator.
Leaves the emulator in light mode with the app following the system.
"""
from native_ui_driver import find_id, click_id, shell, find, click, fill, center, screenshot, check, time


def wait_editor_color(expected):
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        if find(kind='RichEditor').get('backgroundColor') == expected:
            return True
        time.sleep(0.2)
    return False


def select_theme(name):
    click_id('workspace-more')
    click('设置', 'MenuItem')
    find('界面主题', 'Text')
    shell('uitest', 'uiInput', 'click', *center(find(kind='Select')))
    click(name, 'Text')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    find_id('workspace-more')


shell('aa','force-stop','com.niki.xxcode');shell('aa','start','-a','EntryAbility','-b','com.niki.xxcode')
find_id('workspace-more')
click_id('workspace-more');click('文件操作','MenuItem');click('新建文件','MenuItem')
fill('TextInput',f'theme-smoke-{int(time.time())}.js');click('创建','Button')
source = "const message = '元代码';\n// 深浅色主题\nconsole.log(message, 42);"
fill('RichEditor',source)
click_id('workspace-more');click('设置','MenuItem')
find('界面主题','Text')
shell('uitest','uiInput','click',*center(find(kind='Select')))
click('跟随系统','Text')
shell('uitest','uiInput','keyEvent','Back');find_id('workspace-more')
screenshot('follow-system-light')
shell('aa','start','-a','com.huawei.hmos.settings.MainAbility','-b','com.huawei.hmos.settings')
click('显示和亮度','Text');click('浅色, tab_unlock','Column');click('深色, tab_unlock','Column')
shell('aa','start','-a','EntryAbility','-b','com.niki.xxcode');find_id('workspace-more')
screenshot('follow-system-dark')
check('system dark mode updates the active workspace',wait_editor_color('#FF0D0D0D'))
check('dark transition preserves the edited document',find(kind='RichEditor').get('text')==source)
shell('uitest','uiInput','click',*center(find(kind='RichEditor')))
shell('uitest','uiInput','keyEvent','Back')
check('dark reading preserves the editor document',find(kind='RichEditor').get('text')==source)
screenshot('dark-reading')
click_id('workspace-more');click('运行配置','MenuItem');find('运行语言','Text');screenshot('dark-sheet')
shell('uitest','uiInput','keyEvent','Back');find_id('workspace-more')
shell('aa','start','-a','com.huawei.hmos.settings.MainAbility','-b','com.huawei.hmos.settings')
click('浅色, tab_unlock','Column')
shell('aa','start','-a','EntryAbility','-b','com.niki.xxcode');find_id('workspace-more')
screenshot('follow-system-light-again')
check('system light mode updates the active workspace',wait_editor_color('#FFFFFFFF'))
check('light transition preserves the edited document',find(kind='RichEditor').get('text')==source)
shell('uitest','uiInput','click',*center(find(kind='RichEditor')))
shell('uitest','uiInput','keyEvent','Back')
check('light reading preserves the editor document',find(kind='RichEditor').get('text')==source)
screenshot('light-reading')
click_id('workspace-more');click('运行配置','MenuItem');find('运行语言','Text');screenshot('light-sheet')
shell('uitest','uiInput','keyEvent','Back');find_id('workspace-more')
select_theme('鸿蒙深色')
check('manual dark mode updates the workspace',wait_editor_color('#FF0D0D0D'))
shell('aa','force-stop','com.niki.xxcode');shell('aa','start','-a','EntryAbility','-b','com.niki.xxcode')
find_id('workspace-more')
check('manual theme selection survives restart',wait_editor_color('#FF0D0D0D'))
select_theme('鸿蒙浅色')
check('manual light mode updates the workspace',wait_editor_color('#FFFFFFFF'))
select_theme('跟随系统')
check('returning to system mode resolves the current light mode',wait_editor_color('#FFFFFFFF'))
print('System theme checks complete.')
