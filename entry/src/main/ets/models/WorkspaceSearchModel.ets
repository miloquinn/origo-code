/**
 * 工作区搜索结果模型
 */
export interface WorkspaceSearchResult {
  fileName: string;
  filePath: string;
  line: number;
  column: number;
  snippet: string;
}
