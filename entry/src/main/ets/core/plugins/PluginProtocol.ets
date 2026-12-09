import { LanguageDefinition } from '../languages/LanguageDefinition';
import { DocumentSnapshot } from '../document/TextDocument';

export type PluginCapability = 'commands' | 'languages' | 'documents.read' | 'documents.write' | 'runners' | 'artifacts';
export type PluginSettingType = 'toggle' | 'text' | 'number' | 'select';
export type PluginSettingValue = boolean | string | number;
export type PluginSettingsValues = Record<string, PluginSettingValue>;
export interface PluginSettingField {
  key: string;
  title: string;
  description?: string;
  type: PluginSettingType;
  default: PluginSettingValue;
  options?: string[];
}
export interface PluginFile { path: string; bytes: number; sha256: string; }
export interface PluginCommand { id: string; title: string; }
export interface PluginRunner { id: string; title: string; languages: string[]; operations: string[]; timeoutMs: number; }
export interface PluginContributions {
  commands: PluginCommand[];
  languages: LanguageDefinition[];
  runners: PluginRunner[];
}
export interface PluginManifest {
  formatVersion: number;
  apiVersion: number;
  runtime: string;
  id: string;
  name: string;
  publisher: string;
  version: string;
  description: string;
  main: string;
  capabilities: PluginCapability[];
  contributes: PluginContributions;
  settings?: PluginSettingField[];
  files: PluginFile[];
}
export interface InstalledPlugin {
  manifest: PluginManifest;
  revision: string;
  enabled: boolean;
  installedAt: number;
}
export interface PluginArtifact { name: string; mime: string; data: string; }
export interface PluginEdit { uri: string; expectedVersion: number; start: number; end: number; text: string; }
export interface PluginRunResult { edit?: PluginEdit; artifacts: PluginArtifact[]; }
export interface PluginInvocation {
  assetBase: string;
  main: string;
  action: string;
  handler: string;
  capabilities: PluginCapability[];
  files: string[];
  document?: DocumentSnapshot;
  settings?: PluginSettingsValues;
}

export function validPluginPath(path: string): boolean {
  return typeof path === 'string' && path.length > 0 && path.length <= 240 &&
    /^[A-Za-z0-9_.-]+(\/[A-Za-z0-9_.-]+)*$/.test(path) &&
    path.split('/').every((part: string) => part !== '.' && part !== '..' && !part.endsWith('.'));
}

function text(value: string, max: number, empty: boolean = false): boolean {
  return typeof value === 'string' && value.length <= max && (empty || value.trim().length > 0);
}
function requireValue(condition: boolean, message: string): void {
  if (!condition) { throw new Error('插件清单无效：' + message); }
}
function identifier(id: string): boolean {
  return text(id, 128) && /^[a-z][a-z0-9_-]*$/.test(id);
}

// Runtime validation is mandatory: JSON imported from disk is untrusted.
export function parsePluginManifest(source: string): PluginManifest {
  requireValue(source.length <= 262144, '清单过大');
  const m = JSON.parse(source) as PluginManifest;
  requireValue(!!m && typeof m === 'object', '需要 JSON 对象');
  requireValue(m.formatVersion === 1 && m.apiVersion === 1 && m.runtime === 'worker-js', '不支持的包格式、API 或运行时');
  requireValue(text(m.id, 128) && /^[a-z0-9]+([.-][a-z0-9]+)+$/.test(m.id) &&
    !m.id.startsWith('origo.text-tools'), '插件 ID 或保留命名空间');
  requireValue(text(m.name, 96) && text(m.publisher, 128) && text(m.description, 2048, true), '名称、发布者或说明');
  requireValue(text(m.version, 64) && /^\d+\.\d+\.\d+(-[A-Za-z0-9.-]+)?$/.test(m.version), '版本号');
  requireValue(validPluginPath(m.main) && m.main.endsWith('.js'), '入口须为包内 .js 文件');
  const allowed: string[] = ['commands', 'languages', 'documents.read', 'documents.write', 'runners', 'artifacts'];
  requireValue(Array.isArray(m.capabilities) && m.capabilities.length <= allowed.length, '能力列表');
  const capabilities = new Set<string>();
  m.capabilities.forEach((capability: PluginCapability) => {
    requireValue(allowed.includes(capability) && !capabilities.has(capability), '未知或重复能力');
    capabilities.add(capability);
  });
  requireValue(!capabilities.has('documents.write') || capabilities.has('documents.read'), '文档写入需要文档读取');
  const c = m.contributes;
  requireValue(!!c && Array.isArray(c.commands) && Array.isArray(c.languages) && Array.isArray(c.runners), '贡献项列表');
  requireValue(c.commands.length <= 64 && c.languages.length <= 32 && c.runners.length <= 16, '贡献项过多');
  const ids = new Set<string>();
  c.commands.forEach((command: PluginCommand) => {
    requireValue(!!command && text(command.id, 200) && command.id.startsWith(m.id + '.') &&
      /^[a-zA-Z0-9_.-]+$/.test(command.id) && !ids.has(command.id) &&
      text(command.title, 128) && capabilities.has('commands'), '命令声明');
    ids.add(command.id);
  });
  c.languages.forEach((language: LanguageDefinition) => {
    requireValue(!!language && identifier(language.id) && capabilities.has('languages') &&
      !ids.has('language:' + language.id), '语言声明');
    ids.add('language:' + language.id);
    requireValue(Array.isArray(language.extensions) && language.extensions.length <= 32 &&
      language.extensions.every((ext: string) => text(ext, 24) && /^[a-z0-9]+$/.test(ext)), '语言扩展名');
    requireValue(Array.isArray(language.keywords) && language.keywords.length <= 4096 &&
      language.keywords.every((word: string) => text(word, 128)), '关键字');
    requireValue(language.lineComment === undefined || text(language.lineComment, 16), '行注释');
    requireValue(language.blocks === undefined || (Array.isArray(language.blocks) && language.blocks.length <= 32), '词法块');
    language.blocks?.forEach((block) => {
      requireValue(!!block && text(block.open, 16) && text(block.close, 16) &&
        ['comment', 'string'].includes(block.token), '词法块分隔符');
    });
  });
  const languages = new Set<string>();
  c.runners.forEach((runner: PluginRunner) => {
    requireValue(!!runner && text(runner.id, 200) && runner.id.startsWith(m.id + '.') &&
      /^[a-zA-Z0-9_.-]+$/.test(runner.id) && !ids.has(runner.id) &&
      text(runner.title, 128) && capabilities.has('runners') && capabilities.has('documents.read'), '运行器声明');
    ids.add(runner.id);
    requireValue(Array.isArray(runner.languages) && runner.languages.length > 0 && runner.languages.length <= 32 &&
      runner.languages.every((id: string) => identifier(id)), '运行器语言');
    runner.languages.forEach((id: string) => {
      requireValue(!languages.has(id), '同包重复运行器语言');
      languages.add(id);
    });
    requireValue(Array.isArray(runner.operations) && runner.operations.length > 0 &&
      runner.operations.length <= 2 && runner.operations.every((op: string) => ['run', 'build'].includes(op)) &&
      new Set(runner.operations).size === runner.operations.length, '运行器操作');
    requireValue(!runner.operations.includes('build') || capabilities.has('artifacts'), '编译操作需要产物能力');
    requireValue(Number.isInteger(runner.timeoutMs) && runner.timeoutMs >= 1000 && runner.timeoutMs <= 60000, '运行器超时');
  });
  if (m.settings !== undefined) {
    requireValue(Array.isArray(m.settings) && m.settings.length <= 32, '设置项列表');
    const settingKeys = new Set<string>();
    m.settings.forEach((field: PluginSettingField) => {
      requireValue(!!field && text(field.key, 64) && /^[a-zA-Z][a-zA-Z0-9_-]{0,63}$/.test(field.key) &&
        !settingKeys.has(field.key), '设置项键名');
      settingKeys.add(field.key);
      requireValue(text(field.title, 96), '设置项标题');
      requireValue(field.description === undefined || text(field.description, 256, true), '设置项说明');
      requireValue(['toggle', 'text', 'number', 'select'].includes(field.type), '设置项类型');
      if (field.type === 'toggle') {
        requireValue(typeof field.default === 'boolean', '开关设置默认值须为布尔值');
      } else if (field.type === 'number') {
        requireValue(typeof field.default === 'number' && Number.isFinite(field.default), '数值设置默认值须为有限数字');
      } else if (field.type === 'text') {
        requireValue(typeof field.default === 'string' && field.default.length <= 1024, '文本设置默认值');
      } else {
        requireValue(Array.isArray(field.options) && field.options.length > 0 && field.options.length <= 32 &&
          field.options.every((option: string) => text(option, 128)), '下拉选项列表');
        requireValue(typeof field.default === 'string' && !!field.options && field.options.includes(field.default),
          '下拉设置默认值须在选项内');
      }
    });
  }
  requireValue(Array.isArray(m.files) && m.files.length > 0 && m.files.length <= 1024, '包内文件列表');
  const paths = new Set<string>();
  let total = 0;
  m.files.forEach((file: PluginFile) => {
    requireValue(!!file && validPluginPath(file.path) && file.path !== 'manifest.json' &&
      !paths.has(file.path.toLowerCase()), '文件路径或重复文件');
    requireValue(Number.isInteger(file.bytes) && file.bytes >= 0 && file.bytes <= 67108864 &&
      typeof file.sha256 === 'string' && /^[a-f0-9]{64}$/.test(file.sha256), '文件大小或 SHA-256');
    paths.add(file.path.toLowerCase());
    total += file.bytes;
  });
  requireValue(total <= 268435456 && m.files.some((file: PluginFile) => file.path === m.main), '总大小或缺少入口');
  return m;
}

export function resolvePluginSettings(manifest: PluginManifest,
  saved?: PluginSettingsValues): PluginSettingsValues {
  const resolved: PluginSettingsValues = {};
  if (!manifest.settings || manifest.settings.length === 0) {
    return resolved;
  }
  manifest.settings.forEach((field: PluginSettingField) => {
    const candidate = saved ? saved[field.key] : undefined;
    if (candidate !== undefined) {
      if (field.type === 'toggle' && typeof candidate === 'boolean') {
        resolved[field.key] = candidate;
        return;
      }
      if (field.type === 'number' && typeof candidate === 'number' && Number.isFinite(candidate)) {
        resolved[field.key] = candidate;
        return;
      }
      if (field.type === 'text' && typeof candidate === 'string' && candidate.length <= 1024) {
        resolved[field.key] = candidate;
        return;
      }
      if (field.type === 'select' && typeof candidate === 'string' && field.options?.includes(candidate)) {
        resolved[field.key] = candidate;
        return;
      }
    }
    resolved[field.key] = field.default;
  });
  return resolved;
}
