import { describe, it, expect } from '@ohos/hypium';
import { SearchService, SearchOptions } from '../main/ets/services/SearchService';

export default function searchServiceTest() {
  describe('SearchService', () => {
    const service = SearchService.getInstance();

    it('should search case-insensitive plain text by default option set', () => {
      const text = 'Hello\nheLLo\nHELLO';
      const options: SearchOptions = { caseSensitive: false, wholeWord: false, useRegex: false };
      const results = service.search(text, 'hello', options);
      expect(results.length).assertEqual(3);
    });

    it('should respect whole-word option', () => {
      const text = 'cat scatter cat';
      const options: SearchOptions = { caseSensitive: true, wholeWord: true, useRegex: false };
      const results = service.search(text, 'cat', options);
      expect(results.length).assertEqual(2);
    });

    it('should support regex search', () => {
      const text = 'a1 b22 c333';
      const options: SearchOptions = { caseSensitive: true, wholeWord: false, useRegex: true };
      const results = service.search(text, '\\d+', options);
      expect(results.length).assertEqual(3);
    });

    it('should replace all and return replaced count', () => {
      const text = 'foo bar foo';
      const options: SearchOptions = { caseSensitive: true, wholeWord: false, useRegex: false };
      const result = service.replaceAll(text, 'foo', 'baz', options);
      expect(result.text).assertEqual('baz bar baz');
      expect(result.count).assertEqual(2);
    });
  });
}
