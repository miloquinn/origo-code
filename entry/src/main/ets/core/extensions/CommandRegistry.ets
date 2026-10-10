import { CommandHandler, Dispose } from './ExtensionApi';

export interface CommandDescriptor { id: string; title: string; extensionId: string; }
interface CommandEntry { descriptor: CommandDescriptor; handler: CommandHandler; }

export class CommandRegistry {
  private commands: Map<string, CommandEntry> = new Map();

  register(extensionId: string, id: string, title: string, handler: CommandHandler): Dispose {
    if (!id.startsWith(extensionId + '.') || id === extensionId + '.') {
      throw new Error('Command must use its extension namespace');
    }
    if (!title.trim() || this.commands.has(id)) { throw new Error('Invalid or duplicate command'); }
    const entry: CommandEntry = { descriptor: { id, title, extensionId }, handler };
    this.commands.set(id, entry);
    return (): void => { if (this.commands.get(id) === entry) { this.commands.delete(id); } };
  }

  list(): CommandDescriptor[] {
    const descriptors: CommandDescriptor[] = [];
    this.commands.forEach((entry: CommandEntry) => descriptors.push({
      id: entry.descriptor.id, title: entry.descriptor.title, extensionId: entry.descriptor.extensionId
    }));
    return descriptors;
  }

  async execute(id: string, arguments_: string[] = []): Promise<void> {
    const entry = this.commands.get(id);
    if (!entry) { throw new Error('Unknown command: ' + id); }
    await entry.handler(arguments_);
  }
}
