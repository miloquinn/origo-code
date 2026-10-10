"""Check settings viewports and scroll limits on a disposable HarmonyOS emulator."""
from native_ui_driver import (args, shell, nodes, find, center, click, click_id,
                              screenshot, check, time, re)


def rect(node):
    return tuple(map(int, re.findall(r'-?\d+', node['bounds'])))


def settings_list():
    return find(kind='List')


def scroll(direction, count=1):
    left, top, right, bottom = rect(settings_list())
    x = (left + right) // 2
    start = top + (bottom - top) * 4 // 5
    end = top + (bottom - top) // 5
    if direction == 'top':
        start, end = end, start
    for _ in range(count):
        shell('uitest', 'uiInput', 'swipe', x, start, x, end, 400)
    time.sleep(0.3)


def select_theme(name):
    scroll('top', 3)
    shell('uitest', 'uiInput', 'click', *center(find(kind='Select')))
    click(name, 'Text')
    time.sleep(0.3)


def check_settings(entry):
    find('界面主题', 'Text')
    original_theme = find(kind='Select').get('text')
    try:
        for theme, suffix in [('鸿蒙浅色', 'light'), ('鸿蒙深色', 'dark')]:
            select_theme(theme)
            layout = nodes()
            header = next(n for n in layout if n.get('type') == 'TitleBar')
            viewport = settings_list()
            page = next(n for n in layout if n.get('type') == 'root'
                        and n.get('bundleName') == 'com.niki.xxcode')
            check(f'{entry} {suffix}: list reaches behind the title bar',
                  rect(viewport)[1] <= rect(header)[1])
            check(f'{entry} {suffix}: list reaches the page bottom',
                  rect(viewport)[3] == rect(page)[3])
            check(f'{entry} {suffix}: theme control is below the title at rest',
                  rect(find('界面主题', 'Text'))[1] >= rect(header)[3]
                  and rect(find(kind='Select'))[1] >= rect(header)[3])
            screenshot(f'{entry}-{suffix}-top')
            scroll('bottom')
            screenshot(f'{entry}-{suffix}-scroll')
            scroll('bottom', 3)
            rating = find('给个好评', 'Text')
            layout = nodes()
            card = max((n for n in layout if n.get('type') == 'ListItem'
                        and rating['hierarchy'].startswith(n['hierarchy'] + ',')),
                       key=lambda n: len(n['hierarchy']))
            bars = [n for n in layout if n.get('type') == 'TabBar']
            usable_bottom = rect(bars[0])[1] if bars else rect(page)[3]
            screenshot(f'{entry}-{suffix}-bottom')
            check(f'{entry} {suffix}: the final settings card {rect(card)} clears '
                  f'the bottom bar at {usable_bottom}',
                  rect(card)[1] >= rect(header)[3] and rect(card)[3] <= usable_bottom)
    finally:
        select_theme(original_theme)


shell('aa', 'force-stop', 'com.niki.xxcode')
shell('aa', 'start', '-a', 'EntryAbility', '-b', 'com.niki.xxcode')
if any(n.get('text') == '我知道了' for n in nodes()):
    click('我知道了', 'Button')
original_document = find(kind='RichEditor').get('text')
if args.wide:
    click_id('wide-open-settings')
else:
    click('设置', 'Column')
    check_settings('tab')
    click('编辑', 'Column')
    check('switching settings tabs preserves the document',
          find(kind='RichEditor').get('text') == original_document)
    click_id('workspace-more')
    click('设置', 'MenuItem')
check_settings('page')
shell('uitest', 'uiInput', 'keyEvent', 'Back')
check('leaving the settings page preserves the document',
      find(kind='RichEditor').get('text') == original_document)
print('Settings edge-to-edge checks complete.', flush=True)
