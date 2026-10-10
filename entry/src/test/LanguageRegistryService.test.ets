import { describe, it, expect } from '@ohos/hypium';
import { LanguageRegistryService } from '../main/ets/services/LanguageRegistryService';

export default function languageRegistryServiceTest() {
  describe('LanguageRegistryService', () => {
    const registry = LanguageRegistryService.getInstance();

    it('should resolve language from file name', () => {
      expect(registry.getLanguageFromFileName('main.ts')).assertEqual('typescript');
      expect(registry.getLanguageFromFileName('readme.md')).assertEqual('markdown');
      expect(registry.getLanguageFromFileName('unknownfile')).assertEqual('text');
    });

    it('should normalize ets suffix to typescript language', () => {
      expect(registry.getLanguageFromFileName('Index.ets')).assertEqual('typescript');
      expect(registry.getPreferredSuffix('ets')).assertEqual('.ts');
    });

    it('should return sensible preferred suffix for common languages', () => {
      expect(registry.getPreferredSuffix('javascript')).assertEqual('.js');
      expect(registry.getPreferredSuffix('python')).assertEqual('.py');
      expect(registry.getPreferredSuffix('unknown')).assertEqual('.txt');
    });
  });
}
