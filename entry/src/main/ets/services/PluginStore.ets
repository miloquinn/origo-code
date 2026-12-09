import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import zlib from '@ohos.zlib';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { inspectPluginArchive, PluginArchiveEntry } from '../core/plugins/PluginArchive';
import {
  InstalledPlugin, PluginFile, PluginManifest, PluginRunner, PluginSettingsValues,
  parsePluginManifest, resolvePluginSettings, validPluginPath
} from '../core/plugins/PluginProtocol';

export interface PluginCandidate { manifest: PluginManifest; staging: string; }
export interface SelectedPluginRunner { plugin: InstalledPlugin; runner: PluginRunner; }
export interface WorkspaceDevPlugin { id: string; name: string; version: string; dirPath: string; }
interface RegistryEntry { id: string; revision: string; enabled: boolean; installedAt: number; }
const DEV_IGNORED_ENTRIES: string[] = ['.git', '.github', '.DS_Store', 'node_modules', '__pycache__'];

export class PluginStore {
  private static instance: PluginStore = new PluginStore();
  private root: string = '';
  private cache: string = '';
  private plugins: InstalledPlugin[] = [];
  private listeners: (() => void)[] = [];
  private pending: Map<string, PluginCandidate> = new Map();
  private lease: InstalledPlugin | undefined;
  private resourceFiles: fileIo.File[] = [];
  private constructor() {}
  static getInstance(): PluginStore { return PluginStore.instance; }

  init(context: common.UIAbilityContext): void {
    if (this.root) { return; }
    const root = context.filesDir + '/plugins';
    const cache = context.cacheDir + '/plugin-imports';
    this.mkdir(root);
    this.mkdir(cache);
    const plugins: InstalledPlugin[] = [];
    if (fileIo.accessSync(root + '/registry.json')) {
      const records = JSON.parse(fileIo.readTextSync(root + '/registry.json')) as RegistryEntry[];
      if (!Array.isArray(records) || records.length > 128) { throw new Error('插件安装记录损坏'); }
      const ids = new Set<string>();
      records.forEach((record: RegistryEntry) => {
        if (!record || typeof record.id !== 'string' || !/^[a-z0-9]+([.-][a-z0-9]+)+$/.test(record.id) ||
          typeof record.revision !== 'string' || !/^[a-z0-9-]+$/.test(record.revision) ||
          typeof record.enabled !== 'boolean' || !Number.isFinite(record.installedAt) || ids.has(record.id)) {
          throw new Error('插件安装记录损坏');
        }
        const manifest = parsePluginManifest(fileIo.readTextSync(root + '/' + record.id + '/' + record.revision + '/manifest.json'));
        if (manifest.id !== record.id) { throw new Error('插件 ID 与安装记录不符'); }
        plugins.push({ manifest, revision: record.revision, enabled: record.enabled, installedAt: record.installedAt });
        ids.add(record.id);
      });
    }
    this.plugins = plugins;
    this.root = root;
    this.cache = cache;
  }

  private mkdir(path: string): void { if (!fileIo.accessSync(path)) { fileIo.mkdirSync(path, true); } }
  private token(): string { return 'r' + Date.now().toString(36) + '-' + Math.random().toString(36).slice(2); }
  private ready(): void { if (!this.root) { throw new Error('插件管理器尚未初始化'); } }
  private mutable(): void {
    this.ready();
    if (this.lease) { throw new Error('请等待插件运行结束后再修改安装状态'); }
  }
  list(): InstalledPlugin[] { return [...this.plugins]; }
  subscribe(listener: () => void): () => void {
    this.listeners.push(listener);
    return (): void => { this.listeners = this.listeners.filter((item: () => void) => item !== listener); };
  }
  private changed(): void {
    this.listeners.forEach((listener: () => void) => {
      try { listener(); } catch (error) { console.error('刷新插件贡献项失败：' + String(error)); }
    });
  }
  private persist(plugins: InstalledPlugin[]): void {
    const records: RegistryEntry[] = plugins.map((plugin: InstalledPlugin): RegistryEntry => ({
      id: plugin.manifest.id, revision: plugin.revision, enabled: plugin.enabled, installedAt: plugin.installedAt
    }));
    const temporary = this.root + '/registry-' + this.token() + '.json';
    const file = fileIo.openSync(temporary, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, JSON.stringify(records));
      fileIo.fsyncSync(file.fd);
    } finally { fileIo.closeSync(file); }
    try { fileIo.renameSync(temporary, this.root + '/registry.json'); }
    catch (error) { fileIo.unlinkSync(temporary); throw error as Error; }
    this.plugins = plugins;
    this.changed();
  }
  private async hash(path: string): Promise<string> {
    const digest = cryptoFramework.createMd('SHA256');
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      let offset = 0;
      const size = fileIo.statSync(file.fd).size;
      while (offset < size) {
        const buffer = new ArrayBuffer(Math.min(1048576, size - offset));
        const count = fileIo.readSync(file.fd, buffer, { offset });
        if (!count) { throw new Error('插件文件读取不完整'); }
        await digest.update({ data: new Uint8Array(buffer, 0, count) });
        offset += count;
      }
      const result = await digest.digest();
      return Array.from(result.data).map((byte: number) => byte.toString(16).padStart(2, '0')).join('');
    } finally { fileIo.closeSync(file); }
  }

  async prepare(uri: string): Promise<PluginCandidate> {
    this.mutable();
    const staging = this.cache + '/' + this.token();
    this.mkdir(staging);
    const archive = staging + '/package.zip';
    const content = staging + '/content';
    try {
      const source = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const size = fileIo.statSync(source.fd).size;
        if (size < 22 || size > 134217728) { throw new Error('插件包须小于 128 MiB'); }
        await fileIo.copyFile(source.fd, archive);
      } finally { fileIo.closeSync(source); }
      const file = fileIo.openSync(archive, fileIo.OpenMode.READ_ONLY);
      let entries: PluginArchiveEntry[];
      try {
        const buffer = new ArrayBuffer(fileIo.statSync(file.fd).size);
        if (fileIo.readSync(file.fd, buffer) !== buffer.byteLength) { throw new Error('插件包读取不完整'); }
        entries = inspectPluginArchive(buffer);
      } finally { fileIo.closeSync(file); }
      this.mkdir(content);
      await zlib.decompressFile(archive, content);
      const manifest = parsePluginManifest(fileIo.readTextSync(content + '/manifest.json'));
      const files = entries.filter((entry: PluginArchiveEntry) => !entry.directory && entry.path !== 'manifest.json');
      if (files.length !== manifest.files.length) { throw new Error('插件文件与清单不一致'); }
      for (const declared of manifest.files) {
        const entry = files.find((item: PluginArchiveEntry) => item.path === declared.path);
        const path = content + '/' + declared.path;
        if (!entry || entry.bytes !== declared.bytes || !fileIo.statSync(path).isFile() ||
          fileIo.statSync(path).size !== declared.bytes || await this.hash(path) !== declared.sha256) {
          throw new Error('插件文件校验失败：' + declared.path);
        }
      }
      const candidate: PluginCandidate = { manifest, staging };
      this.pending.set(staging, candidate);
      return candidate;
    } catch (error) { this.removeStaging(staging); throw error as Error; }
  }
  discard(candidate: PluginCandidate): void {
    const prepared = this.pending.get(candidate.staging);
    if (!prepared) { return; }
    this.pending.delete(prepared.staging);
    this.removeStaging(prepared.staging);
  }
  private removeStaging(path: string): void {
    if (path.startsWith(this.cache + '/') && fileIo.accessSync(path)) {
      try { fileIo.rmdirSync(path); } catch (_) {}
    }
  }
  private conflicts(manifest: PluginManifest): void {
    manifest.contributes.runners.forEach((runner: PluginRunner) => {
      runner.languages.forEach((language: string) => {
        runner.operations.forEach((operation: string) => {
          const other = this.findRunner(language, operation);
          if (other && other.plugin.manifest.id !== manifest.id) {
            throw new Error(language + ' 已由“' + other.plugin.manifest.name + '”提供，请先停用该插件');
          }
        });
      });
    });
  }
  install(candidate: PluginCandidate): void {
    this.mutable();
    const prepared = this.pending.get(candidate.staging);
    if (!prepared) { throw new Error('导入预览已经失效，请重新选择插件包'); }
    // ArkUI wraps @State DTOs. Resolve the opaque staging handle to the verified
    // store-owned candidate instead of relying on object identity from the UI.
    candidate = prepared;
    if (this.plugins.length >= 128 && !this.plugins.some((plugin: InstalledPlugin) => plugin.manifest.id === candidate.manifest.id)) {
      throw new Error('最多安装 128 个插件');
    }
    const old = this.plugins.find((plugin: InstalledPlugin) => plugin.manifest.id === candidate.manifest.id);
    const enabled = old ? old.enabled : true;
    if (enabled) { this.conflicts(candidate.manifest); }
    const revision = this.token();
    const parent = this.root + '/' + candidate.manifest.id;
    const destination = parent + '/' + revision;
    this.mkdir(parent);
    fileIo.renameSync(candidate.staging + '/content', destination);
    const plugin: InstalledPlugin = { manifest: candidate.manifest, revision, enabled, installedAt: Date.now() };
    try {
      const plugins = this.plugins.filter((item: InstalledPlugin) => item.manifest.id !== plugin.manifest.id);
      this.persist([...plugins, plugin]);
    } catch (error) { fileIo.rmdirSync(destination); throw error as Error; }
    this.discard(candidate);
    if (old) { this.removeRevision(old); }
  }
  setEnabled(id: string, enabled: boolean): void {
    this.mutable();
    const plugin = this.plugins.find((item: InstalledPlugin) => item.manifest.id === id);
    if (!plugin) { throw new Error('插件不存在'); }
    if (enabled) { this.conflicts(plugin.manifest); }
    this.persist(this.plugins.map((item: InstalledPlugin): InstalledPlugin =>
      item.manifest.id === id ? { manifest: item.manifest, revision: item.revision, enabled, installedAt: item.installedAt } : item));
  }
  uninstall(id: string): void {
    this.mutable();
    const old = this.plugins.find((plugin: InstalledPlugin) => plugin.manifest.id === id);
    if (!old) { return; }
    this.persist(this.plugins.filter((plugin: InstalledPlugin) => plugin.manifest.id !== id));
    this.removeRevision(old);
    this.removeSettingsFile(id);
  }
  getPluginSettings(id: string): PluginSettingsValues {
    this.ready();
    const plugin = this.plugins.find((item: InstalledPlugin) => item.manifest.id === id);
    if (!plugin) { return {}; }
    let saved: PluginSettingsValues | undefined;
    const settingsPath = this.root + '/' + id + '/data.json';
    if (fileIo.accessSync(settingsPath)) {
      try {
        const parsed = JSON.parse(fileIo.readTextSync(settingsPath)) as PluginSettingsValues;
        if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
          saved = parsed;
        }
      } catch (_) {}
    }
    return resolvePluginSettings(plugin.manifest, saved);
  }
  savePluginSettings(id: string, values: PluginSettingsValues): PluginSettingsValues {
    this.ready();
    const plugin = this.plugins.find((item: InstalledPlugin) => item.manifest.id === id);
    if (!plugin) { throw new Error('插件不存在'); }
    const normalized = resolvePluginSettings(plugin.manifest, values);
    const parent = this.root + '/' + id;
    this.mkdir(parent);
    const settingsPath = parent + '/data.json';
    const temporary = parent + '/data-' + this.token() + '.json';
    const file = fileIo.openSync(temporary, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, JSON.stringify(normalized, null, 2));
      fileIo.fsyncSync(file.fd);
    } finally { fileIo.closeSync(file); }
    try { fileIo.renameSync(temporary, settingsPath); }
    catch (error) { try { fileIo.unlinkSync(temporary); } catch (_) {} throw error as Error; }
    return normalized;
  }
  scanWorkspaceDevPlugins(workspaceDir: string): WorkspaceDevPlugin[] {
    if (!workspaceDir) { return []; }
    const devRoot = workspaceDir.replace(/\/+$/, '') + '/.origo/plugins';
    if (!fileIo.accessSync(devRoot)) { return []; }
    try {
      if (!fileIo.statSync(devRoot).isDirectory()) { return []; }
    } catch (_) { return []; }
    const result: WorkspaceDevPlugin[] = [];
    let entries: string[] = [];
    try { entries = fileIo.listFileSync(devRoot); } catch (_) { return []; }
    entries.sort().forEach((name: string) => {
      if (DEV_IGNORED_ENTRIES.includes(name) || name.startsWith('.')) { return; }
      const dirPath = devRoot + '/' + name;
      const manifestPath = dirPath + '/manifest.json';
      try {
        if (!fileIo.statSync(dirPath).isDirectory() || !fileIo.accessSync(manifestPath)) { return; }
        const parsed = JSON.parse(fileIo.readTextSync(manifestPath)) as PluginManifest;
        if (parsed && typeof parsed.id === 'string' && typeof parsed.name === 'string' && typeof parsed.version === 'string') {
          result.push({ id: parsed.id, name: parsed.name, version: parsed.version, dirPath });
        }
      } catch (_) {}
    });
    return result;
  }
  async installFromDirectory(dirPath: string): Promise<InstalledPlugin> {
    this.mutable();
    if (!dirPath || !fileIo.accessSync(dirPath) || !fileIo.statSync(dirPath).isDirectory()) {
      throw new Error('开发插件目录不存在');
    }
    const manifestPath = dirPath + '/manifest.json';
    if (!fileIo.accessSync(manifestPath)) {
      throw new Error('开发插件目录缺少 manifest.json');
    }
    const rawManifest = JSON.parse(fileIo.readTextSync(manifestPath)) as PluginManifest;
    const files: PluginFile[] = [];
    const seen = new Set<string>();
    let totalBytes = 0;
    await this.collectDirectoryFiles(dirPath, '', files, seen, (bytes: number) => { totalBytes += bytes; });
    if (files.length === 0 || files.length > 1024 || totalBytes > 134217728) {
      throw new Error('开发插件目录文件数量或体积超出限制');
    }
    rawManifest.files = files;
    const manifestJson = JSON.stringify(rawManifest, null, 2);
    const manifest = parsePluginManifest(manifestJson);
    const staging = this.cache + '/' + this.token();
    const content = staging + '/content';
    this.mkdir(content);
    try {
      const mFile = fileIo.openSync(content + '/manifest.json',
        fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(mFile.fd, manifestJson);
        fileIo.fsyncSync(mFile.fd);
      } finally { fileIo.closeSync(mFile); }
      for (const file of manifest.files) {
        const dest = content + '/' + file.path;
        const slash = dest.lastIndexOf('/');
        if (slash > 0) { this.mkdir(dest.substring(0, slash)); }
        const srcFile = fileIo.openSync(dirPath + '/' + file.path, fileIo.OpenMode.READ_ONLY);
        try { await fileIo.copyFile(srcFile.fd, dest); } finally { fileIo.closeSync(srcFile); }
      }
      const candidate: PluginCandidate = { manifest, staging };
      this.pending.set(staging, candidate);
      this.install(candidate);
      const installed = this.plugins.find((item: InstalledPlugin) => item.manifest.id === manifest.id);
      if (!installed) { throw new Error('热重载后未找到已安装插件'); }
      return installed;
    } catch (error) {
      this.pending.delete(staging);
      this.removeStaging(staging);
      throw error as Error;
    }
  }
  private async collectDirectoryFiles(rootDir: string, relativePrefix: string, files: PluginFile[],
    seen: Set<string>, addBytes: (bytes: number) => void): Promise<void> {
    const currentDir = relativePrefix ? rootDir + '/' + relativePrefix : rootDir;
    const names = fileIo.listFileSync(currentDir).sort();
    for (const name of names) {
      if (DEV_IGNORED_ENTRIES.includes(name)) { continue; }
      const relative = relativePrefix ? relativePrefix + '/' + name : name;
      if (relative === 'manifest.json') { continue; }
      const fullPath = rootDir + '/' + relative;
      const stat = fileIo.statSync(fullPath);
      if (stat.isDirectory()) {
        await this.collectDirectoryFiles(rootDir, relative, files, seen, addBytes);
        continue;
      }
      if (!stat.isFile()) { continue; }
      if (!validPluginPath(relative) || seen.has(relative.toLowerCase())) {
        throw new Error('开发插件包含非法或大小写冲突路径：' + relative);
      }
      if (stat.size > 67108864) {
        throw new Error('开发插件单个文件超过 64 MiB：' + relative);
      }
      seen.add(relative.toLowerCase());
      const sha256 = await this.hash(fullPath);
      files.push({ path: relative, bytes: stat.size, sha256 });
      addBytes(stat.size);
    }
  }
  private removeSettingsFile(id: string): void {
    const settingsPath = this.root + '/' + id + '/data.json';
    if (settingsPath.startsWith(this.root + '/') && fileIo.accessSync(settingsPath)) {
      try { fileIo.unlinkSync(settingsPath); } catch (_) {}
    }
  }
  private removeRevision(plugin: InstalledPlugin): void {
    const directory = this.root + '/' + plugin.manifest.id + '/' + plugin.revision;
    if (directory.startsWith(this.root + '/') && fileIo.accessSync(directory)) {
      try { fileIo.rmdirSync(directory); } catch (_) {}
    }
  }
  findRunner(language: string, operation: string = 'run'): SelectedPluginRunner | undefined {
    for (const plugin of this.plugins) {
      if (!plugin.enabled) { continue; }
      const runner = plugin.manifest.contributes.runners.find((item: PluginRunner) =>
        item.languages.includes(language) && item.operations.includes(operation));
      if (runner) { return { plugin, runner }; }
    }
    return undefined;
  }
  runnerLanguages(): string[] {
    const languages = new Set<string>();
    this.plugins.filter((plugin: InstalledPlugin) => plugin.enabled).forEach((plugin: InstalledPlugin) =>
      plugin.manifest.contributes.runners.forEach((runner: PluginRunner) =>
        runner.languages.forEach((language: string) => languages.add(language))));
    return Array.from(languages);
  }
  beginResources(plugin: InstalledPlugin): string {
    this.ready();
    const installed = this.plugins.find((item: InstalledPlugin) =>
      item.manifest.id === plugin.manifest.id && item.revision === plugin.revision && item.enabled);
    if (!installed || this.lease) { throw new Error('插件已停用、更新或正在运行'); }
    this.lease = installed;
    return 'plugins/' + plugin.manifest.id + '/' + plugin.revision + '/';
  }
  openResource(path: string): number | undefined {
    const plugin = this.lease;
    if (!plugin) { return undefined; }
    const prefix = 'plugins/' + plugin.manifest.id + '/' + plugin.revision + '/';
    if (!path.startsWith(prefix)) { return undefined; }
    const relative = path.substring(prefix.length);
    if (!validPluginPath(relative) || !plugin.manifest.files.some((file) => file.path === relative)) { return undefined; }
    const file = fileIo.openSync(this.root + '/' + plugin.manifest.id + '/' + plugin.revision + '/' + relative, fileIo.OpenMode.READ_ONLY);
    this.resourceFiles.push(file);
    return file.fd;
  }
  endResources(): void {
    this.lease = undefined;
    this.resourceFiles.forEach((file: fileIo.File) => { try { fileIo.closeSync(file); } catch (_) {} });
    this.resourceFiles = [];
  }
  static capabilityLabel(capability: string): string {
    switch (capability) {
      case 'documents.read': return '读取当前文档';
      case 'documents.write': return '修改当前文档';
      case 'commands': return '添加命令';
      case 'languages': return '添加语言与高亮';
      case 'runners': return '运行与编译代码';
      case 'artifacts': return '生成可导出文件';
      default: return capability;
    }
  }
}
