/**
 * 语言注册表服务
 * 统一维护：扩展名 -> language、language -> 默认后缀
 */

export class LanguageRegistryService {
  private static instance: LanguageRegistryService | null = null;

  private readonly extensionToLanguage: Record<string, string> = {
    'txt': 'text',
    'md': 'markdown',
    'markdown': 'markdown',
    'js': 'javascript',
    'mjs': 'javascript',
    'ts': 'typescript',
    'ets': 'typescript',
    'py': 'python',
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
    return this.extensionToLanguage[normalized] || 'text';
  }

  public getPreferredSuffix(language: string): string {
    const normalizedLanguage = this.normalizeLanguage(language);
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
