import { DocumentEdit, DocumentSnapshot } from '../document/TextDocument';
import { LanguageDefinition, LanguageProvider } from '../languages/LanguageDefinition';

export type ExtensionCapability = 'documents.read' | 'documents.write' | 'commands' | 'languages';
export type Dispose = () => void;
export type CommandHandler = (arguments_: string[]) => Promise<void> | void;

export interface ExtensionManifest {
  id: string;
  name: string;
  version: string;
  apiVersion: number;
  capabilities: ExtensionCapability[];
}

// This API is independent of ArkUI. Native extensions never receive page/controller objects.
export interface ExtensionContext {
  readonly extensionId: string;
  getActiveDocument(): DocumentSnapshot | undefined;
  applyEdit(uri: string, expectedVersion: number, edit: DocumentEdit): DocumentSnapshot;
  registerCommand(id: string, title: string, handler: CommandHandler): Dispose;
  registerLanguage(definition: LanguageDefinition): Dispose;
  registerLanguageProvider(provider: LanguageProvider): Dispose;
}

export interface NativeExtension {
  readonly manifest: ExtensionManifest;
  activate(context: ExtensionContext): void;
}

export interface ExtensionWorkspace {
  getActiveDocument: () => DocumentSnapshot | undefined;
  onDocumentChanged: (snapshot: DocumentSnapshot) => void;
}
