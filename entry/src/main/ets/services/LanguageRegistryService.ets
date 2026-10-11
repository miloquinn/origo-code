/**
 * 语言注册表服务
 * 统一维护：扩展名 -> language、language -> 默认后缀
 */

interface LanguageAssociation { registration: number; language: string; }

export class LanguageRegistryService {
  private static instance: LanguageRegistryService | null = null;
  private associations: Map<string, LanguageAssociation[]> = new Map();
  private nextRegistration: number = 0;
  private preferredExtensions: Map<string, PreferredExtension[]> = new Map();

  private readonly extensionToLanguage: Record<string, string> = {
    'txt': 'text',
    'md': 'markdown',
    'markdown': 'markdown',
    'js': 'javascript',
    'mjs': 'javascript',
    'ts': 'typescript',
    'ets': 'typescript',
    'py': 'python',
    'lua': 'lua',
    'sql': 'sql',
    'java': 'java',
    'c': 'c',
    'h': 'c',
    'cpp': 'cpp',
    'cc': 'cpp',
    'cxx': 'cpp',
    'hpp': 'cpp',
    'go': 'go',
    'rs': 'rust',
    'html': 'html',
    'htm': 'html',
    'css': 'css',
    'scss': 'scss',
    'json': 'json',
    'xml': 'xml',
    'yaml': 'yaml',
    'yml': 'yaml'
  };

  private readonly languageToSuffix: Record<string, string> = {
    'text': '.txt',
    'markdown': '.md',
    'javascript': '.js',
    'typescript': '.ts',
    'python': '.py',
    'lua': '.lua',
    'sql': '.sql',
    'java': '.java',
    'c': '.c',
    'cpp': '.cpp',
    'go': '.go',
    'rust': '.rs',
    'html': '.html',
    'css': '.css',
    'scss': '.scss',
    'json': '.json',
    'xml': '.xml',
    'yaml': '.yaml'
  };

  private constructor() {}

  public registerExtensions(language: string, extensions: string[]): () => void {
    const registration = ++this.nextRegistration;
    const normalizedLanguage = this.normalizeLanguage(language);
    const keys = new Set(extensions.map((extension: string) => extension.replace(/^\./, '').toLowerCase()));
    keys.delete('');
    const first = Array.from(keys)[0];
    if (first) {
      const preferred = this.preferredExtensions.get(normalizedLanguage) || [];
      preferred.push({ registration, suffix: '.' + first });
      this.preferredExtensions.set(normalizedLanguage, preferred);
    }
    keys.forEach((key: string) => {
      const entries = this.associations.get(key) || [];
      entries.push({ registration, language: normalizedLanguage });
      this.associations.set(key, entries);
    });
    return (): void => {
      const preferred = this.preferredExtensions.get(normalizedLanguage) || [];
      this.preferredExtensions.set(normalizedLanguage,
        preferred.filter((entry: PreferredExtension) => entry.registration !== registration));
      keys.forEach((key: string) => {
        const entries = this.associations.get(key) || [];
        this.associations.set(key, entries.filter((entry: LanguageAssociation) => entry.registration !== registration));
      });
    };
  }

  public static getInstance(): LanguageRegistryService {
    if (!LanguageRegistryService.instance) {
      LanguageRegistryService.instance = new LanguageRegistryService();
    }
    return LanguageRegistryService.instance;
  }

  public getLanguageFromFileName(fileName: string): string {
    const lastDot = fileName.lastIndexOf('.');
    if (lastDot < 0 || lastDot === fileName.length - 1) {
      return 'text';
    }
    const extension = fileName.substring(lastDot + 1);
    return this.getLanguageFromExtension(extension);
  }

  public getLanguageFromPath(filePath: string): string {
    const slashPos = Math.max(filePath.lastIndexOf('/'), filePath.lastIndexOf('\\'));
    const fileName = slashPos >= 0 ? filePath.substring(slashPos + 1) : filePath;
    return this.getLanguageFromFileName(fileName);
  }

  public getLanguageFromExtension(extension: string): string {
    if (!extension) {
      return 'text';
    }
    const normalized = extension.replace(/^\./, '').toLowerCase();
    const overrides = this.associations.get(normalized);
    return overrides && overrides.length > 0 ? overrides[overrides.length - 1].language :
      (this.extensionToLanguage[normalized] || 'text');
  }

  public getPreferredSuffix(language: string): string {
    const normalizedLanguage = this.normalizeLanguage(language);
    const preferred = this.preferredExtensions.get(normalizedLanguage);
    if (preferred && preferred.length > 0) { return preferred[preferred.length - 1].suffix; }
    return this.languageToSuffix[normalizedLanguage] || '.txt';
  }

  private normalizeLanguage(language: string): string {
    const normalized = (language || '').toLowerCase();
    if (normalized === 'ets') {
      return 'typescript';
    }
    return normalized || 'text';
  }
}

interface PreferredExtension { registration: number; suffix: string; }
