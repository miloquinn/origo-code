"""Exercise system file URIs with a small plugin package, using a disposable emulator."""
import importlib.util
import json
import runpy
import shutil
from pathlib import Path

# Reuse the UI workflow without invoking its full compile test.
helpers = runpy.run_path(str(Path(__file__).with_name('native-plugin-smoke.py')))
globals().update({name: helpers[name] for name in [
    'args', 'output', 'seed', 'restart', 'menu', 'install', 'result',
    'export_file', 'visible_id', 'shell', 'nodes', 'click', 'click_id',
    'find', 'find_id', 'check', 'center', 'time', 'screenshot', 'screen_bounds']})
source = output / 'export-fixture-source'
source.mkdir(exist_ok=True)
package_name = 'local-import-' + str(helpers['time'].time_ns() % 100000000) + '.origo-plugin'
manifest = {
    'formatVersion': 1, 'apiVersion': 1, 'runtime': 'worker-js',
    'id': 'community.export-fixture', 'name': '导入测试文件', 'publisher': 'Origo 测试',
    'version': '1.0.0', 'description': '仅在开发模拟器生成本地导入测试文件。',
    'main': 'main.js', 'capabilities': ['commands', 'artifacts'],
    'contributes': {'commands': [{'id': 'community.export-fixture.package', 'title': '生成导入测试包'}],
                    'languages': [], 'runners': []}}
(source / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False), encoding='utf-8')
(source / 'main.js').write_text("""self.origoPlugin = { commands: {
  'community.export-fixture.package': async (_, api) => {
    api.emitArtifact('PACKAGE_NAME', await api.readBytes('hello.origo-plugin'));
  }
}};""".replace('PACKAGE_NAME', package_name), encoding='utf-8')
shutil.copyfile('build/plugins/community.hello-1.0.0.origo-plugin', source / 'hello.origo-plugin')
spec = importlib.util.spec_from_file_location('packager', Path(__file__).with_name('package-plugin.py'))
packager = importlib.util.module_from_spec(spec)
spec.loader.exec_module(packager)
package = packager.package_plugin(source, output / 'ui-export-fixture.origo-plugin')
seed(package)
restart()
install(package.name, manifest['id'])
menu('扩展命令')
click('生成导入测试包')
result(['已生成'])
menu('导出编译产物')
export_file(package_name)
shell('uitest', 'uiInput', 'keyEvent', 'Back')
menu('插件管理')
click_id('plugins-import')
click('浏览')
click('我的手机', 'Text')
click('Download')
find(text=package_name, timeout=15)
click(package_name)
find_id('plugins-install', timeout=15)
visible_id('plugins-install')
check('system-selected package installs successfully',
      '已安装' in find_id('plugins-message').get('text', ''))
screenshot('system-plugin-imported')
visible_id('plugin-remove-' + manifest['id'])
find(text='卸载 ' + manifest['name'])
click('卸载', 'Text')
for _ in range(4):
    bounds = screen_bounds(nodes())
    shell('uitest', 'uiInput', 'swipe', bounds[2] // 2, 220,
          bounds[2] // 2, bounds[3] - 200, 450)
find(text='插件已卸载')
check('test plugin uninstalls', True)
print('Native system-picker plugin import checks complete.', flush=True)
