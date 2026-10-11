import { validPluginPath } from './PluginProtocol';

export interface PluginArchiveEntry { path: string; bytes: number; directory: boolean; }

// Inspect both ZIP directories before handing a package to the system unzipper.
// Reject traversal, links, encryption, ZIP64, descriptors and ambiguous names.
export function inspectPluginArchive(buffer: ArrayBuffer): PluginArchiveEntry[] {
  const bytes = new Uint8Array(buffer);
  const view = new DataView(buffer);
  const fail = (): never => { throw new Error('插件 ZIP 包损坏、过大或包含不安全的文件路径'); };
  const u16 = (offset: number): number => {
    if (offset < 0 || offset + 2 > bytes.length) { fail(); }
    return view.getUint16(offset, true);
  };
  const u32 = (offset: number): number => {
    if (offset < 0 || offset + 4 > bytes.length) { fail(); }
    return view.getUint32(offset, true);
  };
  const name = (offset: number, length: number): string => {
    if (offset + length > bytes.length) { fail(); }
    let result = '';
    for (let index = offset; index < offset + length; index++) {
      if (bytes[index] < 32 || bytes[index] > 126) { fail(); }
      result += String.fromCharCode(bytes[index]);
    }
    return result;
  };
  if (bytes.length < 22 || bytes.length > 134217728) { fail(); }
  let end = -1;
  for (let offset = bytes.length - 22; offset >= Math.max(0, bytes.length - 65557); offset--) {
    if (u32(offset) === 0x06054b50 && offset + 22 + u16(offset + 20) === bytes.length) { end = offset; break; }
  }
  if (end < 0 || u16(end + 4) || u16(end + 6)) { fail(); }
  const count = u16(end + 10);
  const centralSize = u32(end + 12);
  const centralStart = u32(end + 16);
  if (!count || count > 2048 || count !== u16(end + 8) || centralStart + centralSize !== end) { fail(); }
  const entries: PluginArchiveEntry[] = [];
  const names = new Set<string>();
  let offset = centralStart;
  let total = 0;
  let localEnd = 0;
  for (let index = 0; index < count; index++) {
    if (u32(offset) !== 0x02014b50 || offset + 46 > end) { fail(); }
    const flags = u16(offset + 8);
    const method = u16(offset + 10);
    const compressed = u32(offset + 20);
    const size = u32(offset + 24);
    const length = u16(offset + 28);
    const extraLength = u16(offset + 30);
    const commentLength = u16(offset + 32);
    const local = u32(offset + 42);
    const fullName = name(offset + 46, length);
    const directory = fullName.endsWith('/');
    const path = directory ? fullName.slice(0, -1) : fullName;
    const mode = u32(offset + 38) >>> 16;
    const fileType = mode & 0xf000;
    if (!validPluginPath(path) || names.has(path.toLowerCase()) || u16(offset + 34) ||
      (flags & ~0x0800) || extraLength || ![0, 8].includes(method) || size > 67108864 ||
      (directory && size !== 0) || (fileType && fileType !== (directory ? 0x4000 : 0x8000))) { fail(); }
    names.add(path.toLowerCase());
    if (u32(local) !== 0x04034b50 || local !== localEnd || u16(local + 6) !== flags ||
      u16(local + 8) !== method || u32(local + 14) !== u32(offset + 16) ||
      u32(local + 18) !== compressed || u32(local + 22) !== size ||
      u16(local + 26) !== length || u16(local + 28) || name(local + 30, length) !== fullName) { fail(); }
    localEnd = local + 30 + length + u16(local + 28) + compressed;
    if (localEnd > centralStart || (method === 0 && compressed !== size)) { fail(); }
    total += size;
    if (total > 268435456 || (path === 'manifest.json' && size > 262144)) { fail(); }
    entries.push({ path, bytes: size, directory });
    offset += 46 + length + extraLength + commentLength;
  }
  if (offset !== end || localEnd !== centralStart || !entries.some((entry: PluginArchiveEntry) =>
    entry.path === 'manifest.json' && !entry.directory)) { fail(); }
  // A file cannot also be a parent directory.
  const files = new Set(entries.filter((entry: PluginArchiveEntry) => !entry.directory)
    .map((entry: PluginArchiveEntry) => entry.path.toLowerCase()));
  entries.forEach((entry: PluginArchiveEntry) => {
    const segments = entry.path.toLowerCase().split('/');
    for (let index = 1; index < segments.length; index++) {
      if (files.has(segments.slice(0, index).join('/'))) { fail(); }
    }
  });
  return entries;
}
