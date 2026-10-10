/**
 * 文件标签模型
 * 用于多标签编辑器
 */
import { LanguageRegistryService } from '../services/LanguageRegistryService';

export class FileTab {
  id: string;
  fileName: string;
  filePath: string;
  content: string;
  isModified: boolean;
  language: string;
  private static languageRegistry: LanguageRegistryService = LanguageRegistryService.getInstance();

  constructor(
    id: string,
    fileName: string,
    filePath: string,
    content: string = '',
    language: string = 'text'
  ) {
    this.id = id;
    this.fileName = fileName;
    this.filePath = filePath;
    this.content = content;
    this.isModified = false;
    this.language = language;
  }

  /**
   * 生成唯一ID
   */
  static generateId(): string {
    return `tab_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
  }

  /**
   * 从文件路径获取语言类型
   */
  static getLanguageFromPath(filePath: string): string {
    return FileTab.languageRegistry.getLanguageFromPath(filePath);
  }
}
