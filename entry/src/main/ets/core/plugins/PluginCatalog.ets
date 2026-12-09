export interface CatalogPluginEntry {
  id: string;
  name: string;
  publisher: string;
  version: string;
  description: string;
  category: string;
  apiVersion: number;
  bytes: number;
  sha256: string;
  downloadUrls: string[];
  capabilities: string[];
  languages: string[];
  homepage?: string;
}

export interface PluginCatalog {
  formatVersion: number;
  updatedAt: string;
  plugins: CatalogPluginEntry[];
}

const VALID_ID = /^[a-z0-9]+([.-][a-z0-9]+)+$/;
const VALID_VERSION = /^(\d+)\.(\d+)\.(\d+)(?:-([a-z0-9.-]+))?$/i;
const VALID_SHA256 = /^[a-f0-9]{64}$/;
const VALID_CAPABILITIES = new Set<string>([
  'commands',
  'languages',
  'documents.read',
  'documents.write',
  'runners',
  'artifacts'
]);
const MAX_PACKAGE_BYTES = 134217728;

export function parsePluginCatalog(raw: string): PluginCatalog {
  let parsed: Object;
  try {
    parsed = JSON.parse(raw) as Object;
  } catch (_) {
    throw new Error('在线插件目录 JSON 格式无效');
  }
  if (!parsed || typeof parsed !== 'object') {
    throw new Error('在线插件目录格式无效');
  }
  const catalog = parsed as PluginCatalog;
  if (catalog.formatVersion !== 1 || !Array.isArray(catalog.plugins) || catalog.plugins.length > 200) {
    throw new Error('不支持的插件目录版本');
  }
  const seen = new Set<string>();
  const entries: CatalogPluginEntry[] = [];
  for (const item of catalog.plugins) {
    if (!item || typeof item.id !== 'string' || !VALID_ID.test(item.id) || seen.has(item.id)) {
      throw new Error('插件目录包含无效插件 ID');
    }
    if (typeof item.name !== 'string' || !item.name.trim() ||
      typeof item.publisher !== 'string' || !item.publisher.trim() ||
      typeof item.version !== 'string' || !VALID_VERSION.test(item.version) ||
      typeof item.description !== 'string' ||
      item.apiVersion !== 1) {
      throw new Error(`插件目录条目元数据无效: ${item.id}`);
    }
    if (!Number.isInteger(item.bytes) || item.bytes < 22 || item.bytes > MAX_PACKAGE_BYTES) {
      throw new Error(`插件包大小超出限制: ${item.id}`);
    }
    if (typeof item.sha256 !== 'string' || !VALID_SHA256.test(item.sha256)) {
      throw new Error(`插件包校验哈希无效: ${item.id}`);
    }
    if (!Array.isArray(item.downloadUrls) || item.downloadUrls.length === 0 ||
      item.downloadUrls.some((url: string) => typeof url !== 'string' || !url.startsWith('https://'))) {
      throw new Error(`插件下载地址必须为 HTTPS: ${item.id}`);
    }
    const capabilities = Array.isArray(item.capabilities) ?
      item.capabilities.filter((cap: string) => typeof cap === 'string' && VALID_CAPABILITIES.has(cap)) : [];
    const languages = Array.isArray(item.languages) ?
      item.languages.filter((lang: string) => typeof lang === 'string' && lang.trim().length > 0) : [];
    seen.add(item.id);
    entries.push({
      id: item.id,
      name: item.name.trim(),
      publisher: item.publisher.trim(),
      version: item.version,
      description: item.description.trim(),
      category: typeof item.category === 'string' && item.category.trim() ? item.category.trim() : '工具',
      apiVersion: item.apiVersion,
      bytes: item.bytes,
      sha256: item.sha256,
      downloadUrls: [...item.downloadUrls],
      capabilities,
      languages,
      homepage: typeof item.homepage === 'string' && item.homepage.startsWith('https://') ? item.homepage : undefined
    });
  }
  return {
    formatVersion: 1,
    updatedAt: typeof catalog.updatedAt === 'string' ? catalog.updatedAt : '',
    plugins: entries
  };
}

export function compareVersions(a: string, b: string): number {
  const ma = VALID_VERSION.exec(a);
  const mb = VALID_VERSION.exec(b);
  if (!ma || !mb) {
    return a.localeCompare(b);
  }
  for (let i = 1; i <= 3; i++) {
    const na = Number.parseInt(ma[i], 10);
    const nb = Number.parseInt(mb[i], 10);
    if (na !== nb) {
      return na > nb ? 1 : -1;
    }
  }
  const pa = ma[4] || '';
  const pb = mb[4] || '';
  if (pa === pb) { return 0; }
  if (!pa) { return 1; }
  if (!pb) { return -1; }
  return pa > pb ? 1 : -1;
}

export function formatPackageBytes(bytes: number): string {
  if (bytes < 1024) { return `${bytes} B`; }
  if (bytes < 1024 * 1024) { return `${(bytes / 1024).toFixed(1)} KB`; }
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}
