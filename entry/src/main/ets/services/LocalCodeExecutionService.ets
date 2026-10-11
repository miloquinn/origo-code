import { webview } from '@kit.ArkWeb';
import { PluginInvocation, PluginRunResult } from '../core/plugins/PluginProtocol';

export interface ExecutionResult {
  exitCode: number;
  duration: number;
  language: string;
  pluginResult?: PluginRunResult;
}

interface LocalRunState {
  done: boolean;
  exitCode: number;
  logs: string[];
  result?: PluginRunResult;
}

export class CodeExecutionService {
  private static instance: CodeExecutionService = new CodeExecutionService();
  private nextId: number = 0;
  private activeId: number = 0;
  private constructor() {}

  public static getInstance(): CodeExecutionService { return CodeExecutionService.instance; }
  public getSupportedLanguages(): string[] { return ['javascript', 'typescript', 'python', 'lua', 'sql']; }
  public isLanguageSupported(language: string): boolean { return this.getSupportedLanguages().includes(language); }

  public async stop(controller: webview.WebviewController): Promise<void> {
    const id = this.activeId;
    if (id) { await controller.runJavaScript(`globalThis.origoRuntime?.cancel(${id})`); }
  }

  public async executeCode(controller: webview.WebviewController, code: string, language: string,
    fileName: string, stdin: string, args: string[], timeoutMs: number,
    onOutput: (lines: string[]) => void, plugin?: PluginInvocation): Promise<ExecutionResult> {
    if (this.activeId) { throw new Error('已有代码正在运行'); }
    if (!plugin && !this.isLanguageSupported(language)) { throw new Error('此语言尚未接入本地运行器'); }
    const id = ++this.nextId;
    this.activeId = id;
    const start = Date.now();
    const request = JSON.stringify({ id, code, language, fileName, stdin, args, timeoutMs, plugin });
    try {
      const started = await controller.runJavaScript(`globalThis.origoRuntime?.start(${request}) ?? false`);
      if (started !== 'true') { throw new Error('本地运行器尚未准备好，请稍后重试'); }
      while (Date.now() - start < timeoutMs + 5000) {
        await new Promise<void>((resolve) => { setTimeout(resolve, 100); });
        const result = await controller.runJavaScript(`globalThis.origoRuntime?.poll(${id}) ?? null`);
        const state = JSON.parse(result) as LocalRunState | null;
        if (!state) { throw new Error('本地运行器已重置'); }
        if (!Array.isArray(state.logs) || typeof state.done !== 'boolean' || !Number.isInteger(state.exitCode)) {
          throw new Error('运行器返回了无效结果');
        }
        if (state.logs.length) { onOutput(state.logs); }
        if (state.done) {
          return { exitCode: state.exitCode, duration: Date.now() - start, language, pluginResult: state.result };
        }
      }
      throw new Error('本地运行器响应超时');
    } finally {
      try { await controller.runJavaScript(`globalThis.origoRuntime?.cancel(${id})`); } catch (_) {}
      this.activeId = 0;
    }
  }
}
