import { TextDocument } from './TextDocument';
import { DocumentHistory } from './DocumentHistory';
import { HighlightSession, HighlightUpdate } from '../languages/HighlightSession';
import { LanguageService } from '../languages/LanguageService';
import { LanguageProvider } from '../languages/LanguageDefinition';

export interface HighlightSnapshot {
  generation: number;
  fromVersion: number;
  version: number;
  update: HighlightUpdate;
}

export class DocumentSession {
  readonly document: TextDocument;
  readonly highlight: HighlightSession;
  readonly history: DocumentHistory;
  private cachedVersion: number = 0;
  private provider: LanguageProvider;
  private cachedSnapshot: HighlightSnapshot;

  constructor(uri: string, languageId: string, text: string) {
    this.document = new TextDocument(uri, languageId, text);
    this.provider = LanguageService.getInstance().getProvider(languageId);
    this.highlight = new HighlightSession(this.provider);
    this.history = new DocumentHistory(text, 0);
    this.cachedSnapshot = { generation: 0, fromVersion: 0, version: 0,
      update: { firstLine: 0, endLine: 0, analyzedLines: 0 } };
  }

  setLanguage(languageId: string): void {
    if (this.document.languageId !== languageId) {
      this.document.languageId = languageId;
      this.resetProvider(LanguageService.getInstance().getProvider(languageId));
    }
  }

  ensureHighlight(): HighlightSnapshot {
    const provider = LanguageService.getInstance().getProvider(this.document.languageId);
    if (provider !== this.provider) { this.resetProvider(provider); }
    if (this.cachedVersion !== this.document.version) {
      this.cachedSnapshot = { generation: this.cachedSnapshot.generation + 1,
        fromVersion: this.cachedVersion, version: this.document.version,
        update: this.highlight.update(this.document) };
      this.cachedVersion = this.document.version;
    }
    return this.cachedSnapshot;
  }

  private resetProvider(provider: LanguageProvider): void {
    this.provider = provider;
    this.highlight.resetProvider(provider);
    this.cachedVersion = 0;
  }
}

export class DocumentStore {
  private static instance: DocumentStore = new DocumentStore();
  private sessions: Map<string, DocumentSession> = new Map();
  private constructor() {}
  static getInstance(): DocumentStore { return DocumentStore.instance; }

  open(uri: string, languageId: string, text: string): DocumentSession {
    let session = this.sessions.get(uri);
    if (!session) {
      session = new DocumentSession(uri, languageId, text);
      this.sessions.set(uri, session);
    } else {
      session.setLanguage(languageId);
      if (session.document.getText() !== text) {
        session.document.applyEdit({ start: 0, end: session.document.getText().length, text });
      }
    }
    return session;
  }

  get(uri: string): DocumentSession | undefined { return this.sessions.get(uri); }
  close(uri: string): void { this.sessions.delete(uri); }
}
