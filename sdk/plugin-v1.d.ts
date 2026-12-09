/** Origo external plugin API v1. Runs in a fresh classic Web Worker. */
export interface DocumentSnapshot { uri: string; languageId: string; version: number; text: string; }
export interface PluginContext { code: string; fileName: string; language: string; stdin: string; args: string[]; }
export interface DocumentEdit { uri: string; expectedVersion: number; start: number; end: number; text: string; }
export interface PluginResult { exitCode?: number; edit?: DocumentEdit; }
export type PluginSettingValue = boolean | string | number;
export interface PluginSettingField {
  key: string;
  title: string;
  description?: string;
  type: 'toggle' | 'text' | 'number' | 'select';
  default: PluginSettingValue;
  options?: string[];
}
export interface PluginApi {
  readonly apiVersion: 1;
  log(...values: unknown[]): void;
  assetUrl(path: string): string;
  importScript(path: string): void;
  readBytes(path: string): Promise<Uint8Array>;
  readText(path: string): Promise<string>;
  getSettings<T extends Record<string, PluginSettingValue> = Record<string, PluginSettingValue>>(): T;
  getActiveDocument(): DocumentSnapshot | null;
  replaceDocument(document: DocumentSnapshot, text: string): DocumentEdit;
  emitArtifact(name: string, contents: Uint8Array | ArrayBuffer, mime?: string): void;
}
export type PluginHandler = (context: PluginContext, api: PluginApi) => PluginResult | void | Promise<PluginResult | void>;
export interface OrigoPlugin {
  commands?: Record<string, PluginHandler>;
  runners?: Record<string, { run?: PluginHandler; build?: PluginHandler }>;
}
declare global { var origoPlugin: OrigoPlugin; }
