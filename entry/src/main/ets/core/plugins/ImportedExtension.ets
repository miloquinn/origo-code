import { NativeExtension, ExtensionManifest, ExtensionContext, ExtensionCapability } from '../extensions/ExtensionApi';
import { PluginManifest, PluginCommand } from './PluginProtocol';

// Installed packages declare contributions; their executable code only runs in
// an isolated Worker when the user invokes a command or language operation.
export class ImportedExtension implements NativeExtension {
  readonly manifest: ExtensionManifest;
  private packageManifest: PluginManifest;
  private invoke: (command: string, context: ExtensionContext) => Promise<void>;
  constructor(manifest: PluginManifest, invoke: (command: string, context: ExtensionContext) => Promise<void>) {
    this.packageManifest = manifest;
    this.invoke = invoke;
    const capabilities: ExtensionCapability[] = [];
    manifest.capabilities.forEach((capability) => {
      if (['commands', 'languages', 'documents.read', 'documents.write'].includes(capability)) {
        capabilities.push(capability as ExtensionCapability);
      }
    });
    this.manifest = { id: manifest.id, name: manifest.name, version: manifest.version, apiVersion: 1, capabilities };
  }
  activate(context: ExtensionContext): void {
    this.packageManifest.contributes.languages.forEach((language) => context.registerLanguage(language));
    this.packageManifest.contributes.commands.forEach((command: PluginCommand) =>
      context.registerCommand(command.id, command.title, (): Promise<void> => this.invoke(command.id, context)));
  }
}
