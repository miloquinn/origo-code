import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';

export interface DraftTabEntry {
  id: string;
  fileName: string;
  filePath: string;
  language: string;
  content: string;
  isModified: boolean;
}

export interface DraftSessionSnapshot {
  version: number;
  activeTabId: string;
  workspacePath: string;
  tabs: DraftTabEntry[];
}

const MAX_DRAFT_BYTES = 2 * 1024 * 1024;

export class DraftSessionService {
  private static instance: DraftSessionService = new DraftSessionService();
  private sessionFile: string = '';
  private pendingSnapshot?: DraftSessionSnapshot;
  private saveTimer: number = -1;

  private constructor() {}

  static getInstance(): DraftSessionService {
    return DraftSessionService.instance;
  }

  init(context: common.UIAbilityContext): void {
    this.sessionFile = `${context.filesDir}/session-drafts.json`;
  }

  scheduleSave(snapshot: DraftSessionSnapshot, delayMs: number = 1000): void {
    this.pendingSnapshot = snapshot;
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.flushNow();
    }, delayMs);
  }

  flushNow(): void {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    if (this.pendingSnapshot) {
      const snap = this.pendingSnapshot;
      this.pendingSnapshot = undefined;
      this.save(snap);
    }
  }

  load(): DraftSessionSnapshot | undefined {
    if (!this.sessionFile) {
      return undefined;
    }
    try {
      if (!fileIo.accessSync(this.sessionFile)) {
        return undefined;
      }
      const stat = fileIo.statSync(this.sessionFile);
      if (stat.size <= 0 || stat.size > MAX_DRAFT_BYTES) {
        return undefined;
      }
      const raw = fileIo.readTextSync(this.sessionFile);
      const parsed = JSON.parse(raw) as DraftSessionSnapshot;
      if (!parsed || parsed.version !== 1 || !Array.isArray(parsed.tabs)) {
        return undefined;
      }
      const validTabs: DraftTabEntry[] = [];
      for (const tab of parsed.tabs) {
        if (tab && typeof tab.id === 'string' && typeof tab.fileName === 'string' &&
          typeof tab.filePath === 'string' && typeof tab.language === 'string' &&
          typeof tab.content === 'string' && typeof tab.isModified === 'boolean') {
          validTabs.push(tab);
        }
      }
      if (validTabs.length === 0) {
        return undefined;
      }
      return {
        version: 1,
        activeTabId: typeof parsed.activeTabId === 'string' ? parsed.activeTabId : validTabs[0].id,
        workspacePath: typeof parsed.workspacePath === 'string' ? parsed.workspacePath : '',
        tabs: validTabs
      };
    } catch (error) {
      console.error('读取会话草稿失败:', String(error));
      return undefined;
    }
  }

  save(snapshot: DraftSessionSnapshot): void {
    if (!this.sessionFile) {
      return;
    }
    try {
      const payload = JSON.stringify(snapshot);
      if (payload.length > MAX_DRAFT_BYTES) {
        return;
      }
      const tmpPath = `${this.sessionFile}.tmp`;
      const file = fileIo.openSync(tmpPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, payload);
        fileIo.fsyncSync(file.fd);
      } finally {
        fileIo.closeSync(file);
      }
      fileIo.renameSync(tmpPath, this.sessionFile);
    } catch (error) {
      console.error('保存会话草稿失败:', String(error));
    }
  }
}
