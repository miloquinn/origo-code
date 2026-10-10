import { DocumentStore } from '../document/DocumentStore';
import { DocumentEdit, DocumentSnapshot } from '../document/TextDocument';
import { LanguageService } from '../languages/LanguageService';
import { LanguageDefinition, LanguageProvider } from '../languages/LanguageDefinition';
import { CommandRegistry } from './CommandRegistry';
import { CommandHandler, Dispose, ExtensionCapability, ExtensionContext, ExtensionWorkspace,
  NativeExtension, ExtensionManifest } from './ExtensionApi';

class NativeExtensionContext implements ExtensionContext {
  readonly extensionId: string;
  private active: boolean = true;
  private capabilities: Set<ExtensionCapability>;
  private registrations: Dispose[] = [];
  private host: ExtensionHost;

  constructor(host: ExtensionHost, manifest: ExtensionManifest) {
    this.host = host;
    this.extensionId = manifest.id;
    this.capabilities = new Set(manifest.capabilities);
  }

  private require(capability: ExtensionCapability): void {
    if (!this.active) { throw new Error('Extension has been deactivated'); }
    if (!this.capabilities.has(capability)) { throw new Error('Undeclared capability: ' + capability); }
  }

  getActiveDocument(): DocumentSnapshot | undefined {
    this.require('documents.read');
    return this.host.getActiveDocument();
  }

  applyEdit(uri: string, expectedVersion: number, edit: DocumentEdit): DocumentSnapshot {
    this.require('documents.write');
    return this.host.applyEdit(uri, expectedVersion, edit);
  }

  registerCommand(id: string, title: string, handler: CommandHandler): Dispose {
    this.require('commands');
    const remove = this.host.commands.register(this.extensionId, id, title,
      (arguments_: string[]): Promise<void> | void => { this.require('commands'); return handler(arguments_); });
    this.registrations.push(remove);
    return remove;
  }

  registerLanguage(definition: LanguageDefinition): Dispose {
    this.require('languages');
    const remove = LanguageService.getInstance().registerDefinition(definition);
    this.registrations.push(remove);
    return remove;
  }

  registerLanguageProvider(provider: LanguageProvider): Dispose {
    this.require('languages');
    const remove = LanguageService.getInstance().registerProvider(provider);
    this.registrations.push(remove);
    return remove;
  }

  dispose(): void {
    this.active = false;
    this.registrations.reverse().forEach((remove: Dispose) => remove());
    this.registrations = [];
  }
}

// API v1 hosts compiled, trusted ArkTS extensions. Dynamic packages need a separate isolated host.
export class ExtensionHost {
  readonly commands: CommandRegistry = new CommandRegistry();
  private extensions: Map<string, NativeExtensionContext> = new Map();
  private workspace: ExtensionWorkspace;

  constructor(workspace: ExtensionWorkspace) { this.workspace = workspace; }

  activate(extension: NativeExtension): void {
    const manifest = extension.manifest;
    if (manifest.apiVersion !== 1 || !/^[a-z0-9]+([.-][a-z0-9]+)+$/.test(manifest.id)) {
      throw new Error('Unsupported extension API or invalid id');
    }
    if (this.extensions.has(manifest.id)) { throw new Error('Extension is already active'); }
    const context = new NativeExtensionContext(this, manifest);
    try {
      extension.activate(context);
      this.extensions.set(manifest.id, context);
    } catch (error) { context.dispose(); throw error as Error; }
  }

  deactivate(id: string): void {
    this.extensions.get(id)?.dispose();
    this.extensions.delete(id);
  }

  dispose(): void {
    this.extensions.forEach((context: NativeExtensionContext) => context.dispose());
    this.extensions.clear();
  }

  getActiveDocument(): DocumentSnapshot | undefined { return this.workspace.getActiveDocument(); }

  applyEdit(uri: string, expectedVersion: number, edit: DocumentEdit): DocumentSnapshot {
    const session = DocumentStore.getInstance().get(uri);
    // The first UI bridge supports the active document; background documents follow with event subscriptions.
    if (!session || this.workspace.getActiveDocument()?.uri !== uri) { throw new Error('Document is not active'); }
    session.document.applyEdit(edit, expectedVersion);
    const snapshot = session.document.snapshot();
    this.workspace.onDocumentChanged(snapshot);
    return snapshot;
  }
}
