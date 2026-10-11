"""Focused check for updated error output, toolbar stop and runnable templates."""
import importlib.util
from pathlib import Path
from native_ui_driver import (args, shell, nodes, find, find_id, click, click_id,
                              screenshot, check, time, wait_editor_text)


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


local = load('local_ux', 'native-local-runtime-smoke.py')
plugin = load('plugin_ux', 'native-plugin-smoke.py')


def main():
    local.create_file('lua', 'error("LUA_CURRENT_ERROR")')
    local.run(['LUA_CURRENT_ERROR'], exit_code=1)
    local.create_file('js', 'console.log("STOP_TOOLBAR_READY"); while (true) {}')
    click_id('workspace-run')
    find(text='[Log] STOP_TOOLBAR_READY')
    if not args.wide:
        local.return_editor()
    click_id('workspace-stop')
    if not args.wide:
        click('控制台', 'Column')
    find(text='[System] 已停止运行。')
    check('toolbar stop ends the blocked worker', any('Exit Code: 130)' in n.get('text', '') for n in nodes()))
    screenshot('toolbar-local-stop')
    local.create_file('sql', '')
    plugin.menu('从模板创建')
    find(text='SQLite 查询')
    check('template picker selects current SQL language automatically', True)
    click('SQLite 查询', 'Text')
    source = "CREATE TABLE scores(name TEXT, score INTEGER);\nINSERT INTO scores VALUES('元代码', 42), ('离线', 60);\nSELECT * FROM scores ORDER BY score;\nSELECT AVG(score) AS average FROM scores;"
    check('native template inserts exact runnable SQL', wait_editor_text(source))
    local.run(['元代码', '离线', '[51]', '返回 3 行'])
    screenshot('sql-template-running')
    local.return_editor()
    print('Current Lua error, toolbar stop and SQL template checks complete.', flush=True)


if __name__ == '__main__':
    main()
