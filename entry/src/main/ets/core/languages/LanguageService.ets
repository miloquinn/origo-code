import { LanguageDefinition, LanguageProvider, GrammarLanguageProvider } from './LanguageDefinition';
import { LanguageRegistryService } from '../../services/LanguageRegistryService';
import { MarkdownLanguageProvider } from './MarkdownLanguageProvider';

export class LanguageService {
  private static instance: LanguageService = new LanguageService();
  private providers: Map<string, ProviderRegistration[]> = new Map();
  private textProvider: LanguageProvider;
  private constructor() {
    this.textProvider = new GrammarLanguageProvider({ id: 'text', extensions: ['txt'], keywords: [] });
    this.registerProvider(new MarkdownLanguageProvider());
    const js = 'function const let var if else for while return import export class extends async await try catch throw new this super static private public protected interface type enum namespace switch case break continue true false null undefined'.split(' ');
    const common = 'class if else for while return import public private protected static void int float double char bool new this try catch throw switch case break continue package extends implements fn let mut pub struct impl trait use mod match loop enum self Self func var const type defer go select range'.split(' ');
    ['javascript', 'typescript', 'arkts', 'ets'].forEach((id: string) => {
      this.registerDefinition({ id, extensions: [], keywords: js, lineComment: '//', blocks: [
        { open: '/*', close: '*/', token: 'comment' }, { open: '`', close: '`', token: 'string' }
      ] });
    });
    ['java', 'c', 'cpp', 'go', 'rust'].forEach((id: string) => {
      this.registerDefinition({ id, extensions: [], keywords: common, lineComment: '//',
        blocks: [{ open: '/*', close: '*/', token: 'comment' }] });
    });
    this.registerDefinition({ id: 'python', extensions: [],
      keywords: 'def class if elif else for while return import from as try except finally with lambda pass break continue yield async await True False None and or not in is'.split(' '), lineComment: '#', blocks: [
        { open: '"""', close: '"""', token: 'string' }, { open: "'''", close: "'''", token: 'string' }
      ] });
    this.registerDefinition({ id: 'json', extensions: [], keywords: ['true', 'false', 'null'] });
    this.registerDefinition({ id: 'lua', extensions: [],
      keywords: 'and break do else elseif end false for function goto if in local nil not or repeat return then true until while'.split(' '),
      lineComment: '--', blocks: [{ open: '--[[', close: ']]', token: 'comment' },
        { open: '[[', close: ']]', token: 'string' }] });
    this.registerDefinition({ id: 'sql', extensions: [],
      keywords: 'select from where insert into values update set delete create table drop alter join left right inner outer on as group by order having limit offset distinct union all null is not and or case when then else end begin commit rollback primary key unique index default constraint references with recursive explain pragma ascending descending asc desc'.split(' '),
      lineComment: '--', blocks: [{ open: '/*', close: '*/', token: 'comment' }] });
    ['css', 'scss'].forEach((id: string) => this.registerDefinition({ id, extensions: [], keywords: [],
      blocks: [{ open: '/*', close: '*/', token: 'comment' }] }));
    ['html', 'xml'].forEach((id: string) => this.registerDefinition({ id, extensions: [], keywords: [],
      blocks: [{ open: '<!--', close: '-->', token: 'comment' }] }));
    this.registerDefinition({ id: 'yaml', extensions: [], keywords: ['true', 'false', 'null'], lineComment: '#' });
  }

  static getInstance(): LanguageService { return LanguageService.instance; }
  getProvider(languageId: string): LanguageProvider {
    const entries = this.providers.get(languageId.toLowerCase());
    return entries && entries.length > 0 ? entries[entries.length - 1].provider : this.textProvider;
  }

  registerDefinition(definition: LanguageDefinition): () => void {
    const provider = new GrammarLanguageProvider(definition);
    const removeProvider = this.registerProvider(provider);
    const removeExtensions = LanguageRegistryService.getInstance().registerExtensions(definition.id, definition.extensions);
    return (): void => { removeProvider(); removeExtensions(); };
  }

  // Compiled ArkTS extensions can implement arbitrary language analysis behind this interface.
  registerProvider(provider: LanguageProvider): () => void {
    const id = provider.id.toLowerCase();
    const providers = this.providers.get(id) || [];
    const registration: ProviderRegistration = { provider };
    providers.push(registration);
    this.providers.set(id, providers);
    return (): void => {
      const index = providers.indexOf(registration);
      if (index >= 0) { providers.splice(index, 1); }
    };
  }
}

interface ProviderRegistration { provider: LanguageProvider; }
