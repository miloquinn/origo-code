"""Verify Lua/SQLite, stopping, and the upgraded C++ plugin on an emulator."""
import shutil
from pathlib import Path
from native_ui_driver import (args, shell, nodes, find, find_id, click, click_id,
                              screenshot, check, time, output)
import importlib.util

def load(name, file):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


local = load('local_smoke', 'native-local-runtime-smoke.py')
plugin = load('plugin_smoke', 'native-plugin-smoke.py')


def main():
    plugin.restart()
    local.configure()
    local.create_file('lua', 'local n=io.read("*n"); io.read("*l"); print("NATIVE_LUA_OK", n*2, io.stdin:read("*l"), arg[1]); io.write("LUA_BUFFER_OK")')
    local.configure('21\n元代码\n', 'local')
    local.run(['NATIVE_LUA_OK', '42', '元代码', 'local', 'LUA_BUFFER_OK'])
    screenshot('lua-local-output')
    local.create_file('lua', 'error("NATIVE_LUA_ERROR")')
    local.run(['NATIVE_LUA_ERROR'], exit_code=1)
    local.create_file('lua', 'print("LUA_STOP_READY"); while true do end')
    click_id('workspace-run')
    find(text='LUA_STOP_READY', timeout=20)
    click_id('console-stop')
    find(text='[System] 已停止运行。')
    completion = next(n.get('text', '') for n in nodes() if 'Execution completed in' in n.get('text', ''))
    check('native stop terminates the blocked Lua VM', 'Exit Code: 130)' in completion)
    screenshot('local-runtime-stopped')
    local.configure()
    local.create_file('sql', "BEGIN; CREATE TABLE a(n, name); INSERT INTO a VALUES(42, '元代码'); COMMIT; SELECT name, n FROM a; SELECT 'NATIVE_SQL_OK', 6*7;")
    local.run(['元代码', 'NATIVE_SQL_OK', '42', '返回 2 行'])
    screenshot('sqlite-local-output')
    local.create_file('sql', 'SELECT * FROM a;')
    local.run(['no such table'], exit_code=1)
    local.create_file('sql', 'WITH RECURSIVE x(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM x) SELECT sum(n) FROM x;')
    local.configure(timeout_ms=2000)
    local.run(['执行超时'], exit_code=124)
    local.configure()
    local.create_file('py', 'import math\nprint("NATIVE_PY_STILL_OK", math.factorial(5))')
    local.run(['NATIVE_PY_STILL_OK 120'])
    # The same ID replaces v1.0.0 and keeps the C runner while adding C++.
    package = output / 'ui-cpp-wasm.origo-plugin'
    shutil.copyfile(Path('build/plugins/community.c-wasm-1.1.0.origo-plugin'), package)
    plugin.seed(package)
    plugin.restart()
    plugin.install(package.name, 'community.c-wasm')
    source = '#include <iostream>\n#include <vector>\n#include <numeric>\nint main(){std::vector<int> v{20,22};std::cout<<"NATIVE_CPP_OK "<<std::accumulate(v.begin(),v.end(),0)<<std::endl;}\n'
    local.create_file('cpp', source)
    filename = find(kind='RichEditor').get('text', '')
    check('C++ source reaches the editor exactly', filename == source)
    plugin.menu('运行配置')
    from native_ui_driver import center
    shell('uitest', 'uiInput', 'click', *center(find(kind='Select', occurrence=1)))
    click('标准')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    find_id('workspace-more')
    click_id('workspace-run')
    plugin.result(['NATIVE_CPP_OK 42'])
    screenshot('cpp-local-output')
    plugin.menu('构建 / 打包')
    plugin.result(['CPP_COMPILED_OK', '已生成'])
    plugin.menu('导出编译产物')
    artifact = next(n.get('id') for n in nodes() if n.get('id', '').startswith('artifact-export-'))
    check('C++ build creates a WASM export entry', artifact.endswith('.wasm'))
    screenshot('cpp-local-artifact')
    if not args.wide:
        plugin.export_file(artifact[len('artifact-export-'):])
        screenshot('cpp-local-exported')
    shell('uitest', 'uiInput', 'keyEvent', 'Back')
    local.create_file('c', '#include <stdio.h>\nint main(void){printf("NATIVE_C_STILL_OK 42\\n");return 0;}')
    local.run(['NATIVE_C_STILL_OK 42'], timeout=90)
    local.return_editor()
    print('Lua, SQL, C++, C/Python regression, stop, timeout and WASM build checks complete.', flush=True)


if __name__ == '__main__':
    main()
