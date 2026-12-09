import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { PLUGIN_CATALOG_URLS } from '../common/AppLinks';
import { CatalogPluginEntry, PluginCatalog, parsePluginCatalog } from '../core/plugins/PluginCatalog';

export interface CatalogFetchResult {
  catalog: PluginCatalog;
  fromCache: boolean;
  sourceUrl: string;
}

interface GitHubReleaseAsset {
  name?: string;
  size?: number;
  browser_download_url?: string;
}

interface GitHubLatestRelease {
  tag_name?: string;
  assets?: GitHubReleaseAsset[];
}

export class PluginMarketplaceService {
  private static instance: PluginMarketplaceService = new PluginMarketplaceService();

  private constructor() {}

  static getInstance(): PluginMarketplaceService {
    return PluginMarketplaceService.instance;
  }

  private ensureDir(path: string): void {
    if (!fileIo.accessSync(path)) {
      fileIo.mkdirSync(path, true);
    }
  }

  private cacheFilePath(context: common.UIAbilityContext): string {
    const dir = `${context.filesDir}/plugins`;
    this.ensureDir(dir);
    return `${dir}/catalog-cache.json`;
  }

  async fetchCatalog(context: common.UIAbilityContext, forceRefresh: boolean = false): Promise<CatalogFetchResult> {
    const cachePath = this.cacheFilePath(context);
    if (!forceRefresh && fileIo.accessSync(cachePath)) {
      try {
        const stat = fileIo.statSync(cachePath);
        if (Date.now() - stat.mtime * 1000 < 5 * 60 * 1000) {
          const cached = parsePluginCatalog(fileIo.readTextSync(cachePath));
          return { catalog: cached, fromCache: true, sourceUrl: 'cache' };
        }
      } catch (_) {}
    }

    let lastError: string = '无法连接在线插件目录';
    for (const url of PLUGIN_CATALOG_URLS) {
      const client = http.createHttp();
      try {
        const response = await client.request(url, {
          method: http.RequestMethod.GET,
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 10000,
          readTimeout: 12000
        });
        if (response.responseCode >= 200 && response.responseCode < 300 && typeof response.result === 'string') {
          const catalog = parsePluginCatalog(response.result);
          try {
            const tmp = `${cachePath}.tmp`;
            const file = fileIo.openSync(tmp, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
            try {
              fileIo.writeSync(file.fd, response.result);
              fileIo.fsyncSync(file.fd);
            } finally {
              fileIo.closeSync(file);
            }
            fileIo.renameSync(tmp, cachePath);
          } catch (_) {}
          return { catalog, fromCache: false, sourceUrl: url };
        }
        lastError = `目录请求返回状态 ${response.responseCode}`;
      } catch (error) {
        lastError = error instanceof Error ? error.message : String(error);
      } finally {
        client.destroy();
      }
    }

    if (fileIo.accessSync(cachePath)) {
      const cached = parsePluginCatalog(fileIo.readTextSync(cachePath));
      return { catalog: cached, fromCache: true, sourceUrl: 'cache' };
    }
    throw new Error(lastError);
  }

  async downloadPlugin(
    context: common.UIAbilityContext,
    entry: CatalogPluginEntry,
    onProgress?: (receivedBytes: number, totalBytes: number) => void
  ): Promise<string> {
    const downloadDir = `${context.cacheDir}/plugin-downloads`;
    this.ensureDir(downloadDir);
    const safeName = `${entry.id}-${entry.version}.origo-plugin`;
    const targetPath = `${downloadDir}/${safeName}`;

    let lastError: string = '下载失败';
    for (const url of entry.downloadUrls) {
      const tmpPath = `${targetPath}.${Date.now()}.part`;
      try {
        await this.streamUrlToFile(url, tmpPath, entry.bytes, onProgress);
        const stat = fileIo.statSync(tmpPath);
        if (stat.size !== entry.bytes) {
          throw new Error(`插件大小不匹配：期望 ${entry.bytes} 字节，实际 ${stat.size} 字节`);
        }
        const actualHash = await this.computeSha256(tmpPath);
        if (actualHash !== entry.sha256) {
          throw new Error('插件包 SHA-256 校验未通过');
        }
        if (fileIo.accessSync(targetPath)) {
          fileIo.unlinkSync(targetPath);
        }
        fileIo.renameSync(tmpPath, targetPath);
        return targetPath;
      } catch (error) {
        lastError = error instanceof Error ? error.message : String(error);
        if (fileIo.accessSync(tmpPath)) {
          try { fileIo.unlinkSync(tmpPath); } catch (_) {}
        }
      }
    }
    throw new Error(lastError);
  }

  normalizeGitHubRepo(input: string): string {
    let trimmed = input.trim();
    trimmed = trimmed.replace(/^https?:\/\/github\.com\//i, '').replace(/\/+$/, '').replace(/\.git$/i, '');
    if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(trimmed)) {
      throw new Error('请输入有效的 GitHub 仓库地址，例如 owner/repo');
    }
    return trimmed;
  }

  async downloadFromGitHubRepo(
    context: common.UIAbilityContext,
    repoInput: string,
    onProgress?: (receivedBytes: number, totalBytes: number) => void
  ): Promise<string> {
    const slug = this.normalizeGitHubRepo(repoInput);
    const repoName = slug.split('/')[1].toLowerCase();
    const apiUrl = `https://api.github.com/repos/${slug}/releases/latest`;
    const client = http.createHttp();
    let release: GitHubLatestRelease;
    try {
      const response = await client.request(apiUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        header: { 'User-Agent': 'origo-code', 'Accept': 'application/vnd.github+json' },
        connectTimeout: 10000,
        readTimeout: 15000
      });
      if (response.responseCode === 404) {
        throw new Error(`未在 ${slug} 找到已发布的 Release`);
      }
      if (response.responseCode < 200 || response.responseCode >= 300 || typeof response.result !== 'string') {
        throw new Error(`GitHub API 返回状态 ${response.responseCode}`);
      }
      release = JSON.parse(response.result) as GitHubLatestRelease;
    } finally {
      client.destroy();
    }

    const assets = (release.assets ?? []).filter((asset: GitHubReleaseAsset) =>
      typeof asset.name === 'string' && asset.name.endsWith('.origo-plugin') &&
      typeof asset.browser_download_url === 'string' && asset.browser_download_url.startsWith('https://'));
    if (assets.length === 0) {
      throw new Error(`${slug} 最新 Release 中没有 .origo-plugin 安装包`);
    }
    const chosen = assets.find((asset: GitHubReleaseAsset) =>
      (asset.name ?? '').toLowerCase().includes(repoName)) ?? assets[0];
    const assetName = chosen.name as string;
    const downloadUrl = chosen.browser_download_url as string;
    const expectedBytes = typeof chosen.size === 'number' && chosen.size > 0 ? chosen.size : 0;

    const downloadDir = `${context.cacheDir}/plugin-downloads`;
    this.ensureDir(downloadDir);
    const safeFileName = assetName.replace(/[^A-Za-z0-9_.-]/g, '_');
    const targetPath = `${downloadDir}/${safeFileName}`;
    const tmpPath = `${targetPath}.${Date.now()}.part`;
    try {
      await this.streamUrlToFile(downloadUrl, tmpPath, expectedBytes, onProgress);
      const stat = fileIo.statSync(tmpPath);
      if (expectedBytes > 0 && stat.size !== expectedBytes) {
        throw new Error(`插件大小不匹配：期望 ${expectedBytes} 字节，实际 ${stat.size} 字节`);
      }
      if (fileIo.accessSync(targetPath)) {
        fileIo.unlinkSync(targetPath);
      }
      fileIo.renameSync(tmpPath, targetPath);
      return targetPath;
    } catch (error) {
      if (fileIo.accessSync(tmpPath)) {
        try { fileIo.unlinkSync(tmpPath); } catch (_) {}
      }
      throw error as Error;
    }
  }

  private async streamUrlToFile(
    url: string,
    filePath: string,
    expectedBytes: number,
    onProgress?: (receivedBytes: number, totalBytes: number) => void
  ): Promise<void> {
    const client = http.createHttp();
    const file = fileIo.openSync(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    let received = 0;
    let writeError: Error | undefined;
    try {
      client.on('dataReceive', (chunk: ArrayBuffer) => {
        if (writeError) { return; }
        if (received + chunk.byteLength > 134217728) {
          writeError = new Error('插件包体积超过 128 MiB 上限');
          return;
        }
        try {
          fileIo.writeSync(file.fd, chunk);
          received += chunk.byteLength;
          onProgress?.(received, expectedBytes);
        } catch (err) {
          writeError = err instanceof Error ? err : new Error(String(err));
        }
      });
      const status = await client.requestInStream(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 15000,
        readTimeout: 120000
      });
      if (writeError) { throw writeError; }
      if (status < 200 || status >= 300) {
        throw new Error(`下载返回 HTTP ${status}`);
      }
      fileIo.fsyncSync(file.fd);
    } finally {
      try { client.off('dataReceive'); } catch (_) {}
      client.destroy();
      try { fileIo.closeSync(file); } catch (_) {}
    }
  }

  private async computeSha256(path: string): Promise<string> {
    const digest = cryptoFramework.createMd('SHA256');
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      let offset = 0;
      const size = fileIo.statSync(file.fd).size;
      while (offset < size) {
        const buffer = new ArrayBuffer(Math.min(1048576, size - offset));
        const count = fileIo.readSync(file.fd, buffer, { offset });
        if (!count) { throw new Error('读取下载文件失败'); }
        await digest.update({ data: new Uint8Array(buffer, 0, count) });
        offset += count;
      }
      const result = await digest.digest();
      return Array.from(result.data).map((byte: number) => byte.toString(16).padStart(2, '0')).join('');
    } finally {
      fileIo.closeSync(file);
    }
  }
}
