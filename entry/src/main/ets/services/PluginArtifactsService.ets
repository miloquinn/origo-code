import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { PluginArtifact, PluginManifest, validPluginPath } from '../core/plugins/PluginProtocol';

export interface BuildArtifact {
  name: string;
  mime: string;
  bytes: number;
  path: string;
  plugin: string;
  createdAt: number;
}
interface ArtifactIndex { generation: string; artifacts: BuildArtifact[]; }

export class PluginArtifactsService {
  private static instance: PluginArtifactsService = new PluginArtifactsService();
  private root: string = '';
  private index: ArtifactIndex = { generation: '', artifacts: [] };
  private constructor() {}
  static getInstance(): PluginArtifactsService { return PluginArtifactsService.instance; }
  init(context: common.UIAbilityContext): void {
    if (this.root) { return; }
    this.root = context.filesDir + '/build-artifacts';
    if (!fileIo.accessSync(this.root)) { fileIo.mkdirSync(this.root, true); }
    if (fileIo.accessSync(this.root + '/index.json')) {
      try {
        const index = JSON.parse(fileIo.readTextSync(this.root + '/index.json')) as ArtifactIndex;
        if (!index || !/^[a-z0-9-]+$/.test(index.generation) || !Array.isArray(index.artifacts) || index.artifacts.length > 8) {
          throw new Error('Invalid artifact index');
        }
        const prefix = this.root + '/' + index.generation + '/';
        if (index.artifacts.some((artifact: BuildArtifact) => !artifact || !validPluginPath(artifact.name) ||
          artifact.name.includes('/') || artifact.path !== prefix + artifact.name)) { throw new Error('Invalid artifact path'); }
        this.index = index;
      } catch (_) { this.index = { generation: '', artifacts: [] }; }
    }
  }
  list(): BuildArtifact[] { return [...this.index.artifacts]; }
  accept(manifest: PluginManifest, artifacts: PluginArtifact[]): BuildArtifact[] {
    if (!Array.isArray(artifacts) || artifacts.length > 8) { throw new Error('插件产物数量超出上限'); }
    if (!artifacts.length) { return []; }
    if (!this.root || !manifest.capabilities.includes('artifacts')) { throw new Error('插件未声明生成文件能力'); }
    const names = new Set<string>();
    const buffers: Uint8Array[] = [];
    let total = 0;
    artifacts.forEach((artifact: PluginArtifact) => {
      if (!artifact || !validPluginPath(artifact.name) || artifact.name.includes('/') ||
        names.has(artifact.name.toLowerCase()) || typeof artifact.mime !== 'string' || artifact.mime.length > 128 ||
        !/^[a-z0-9.+-]+\/[a-z0-9.+-]+$/.test(artifact.mime) ||
        typeof artifact.data !== 'string' || artifact.data.length > 11184812 ||
        !/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(artifact.data)) {
        throw new Error('插件产物名称、类型或内容无效');
      }
      const data = new util.Base64Helper().decodeSync(artifact.data);
      total += data.byteLength;
      if (data.byteLength > 8388608 || total > 16777216) { throw new Error('单个产物最多 8 MiB，每次最多 16 MiB'); }
      names.add(artifact.name.toLowerCase());
      buffers.push(data);
    });
    const generation = 'b' + Date.now().toString(36) + '-' + Math.random().toString(36).slice(2);
    const directory = this.root + '/' + generation;
    fileIo.mkdirSync(directory);
    const records: BuildArtifact[] = [];
    const temporary = this.root + '/index-' + generation + '.json';
    try {
      artifacts.forEach((artifact: PluginArtifact, index: number) => {
        const path = directory + '/' + artifact.name;
        const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
        try {
          const bytes = buffers[index];
          const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
          if (fileIo.writeSync(file.fd, buffer) !== bytes.byteLength) {
            throw new Error('编译产物写入不完整');
          }
          fileIo.fsyncSync(file.fd);
        } finally { fileIo.closeSync(file); }
        records.push({ name: artifact.name, mime: artifact.mime, bytes: buffers[index].byteLength,
          path, plugin: manifest.id, createdAt: Date.now() });
      });
      const next: ArtifactIndex = { generation, artifacts: records };
      const file = fileIo.openSync(temporary, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try { fileIo.writeSync(file.fd, JSON.stringify(next)); fileIo.fsyncSync(file.fd); }
      finally { fileIo.closeSync(file); }
      fileIo.renameSync(temporary, this.root + '/index.json');
      const previous = this.index.generation;
      this.index = next;
      if (previous) { try { fileIo.rmdirSync(this.root + '/' + previous); } catch (_) {} }
      return records;
    } catch (error) {
      if (fileIo.accessSync(temporary)) { fileIo.unlinkSync(temporary); }
      if (fileIo.accessSync(directory)) { fileIo.rmdirSync(directory); }
      throw error as Error;
    }
  }
}
