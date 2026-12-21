import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/features/editor/widgets/link_editor_sheet.dart';

void main() {
  test('normalizes bare domains and keeps explicit schemes', () {
    expect(normalizeLinkHref('example.com/path'), 'https://example.com/path');
    expect(normalizeLinkHref(' www.example.com '), 'https://www.example.com');
    expect(normalizeLinkHref('https://example.com'), 'https://example.com');
    expect(normalizeLinkHref('mailto:hi@example.com'), 'mailto:hi@example.com');
    expect(normalizeLinkHref('/archives/1'), '/archives/1');
    expect(normalizeLinkHref('#section'), '#section');
    expect(
      normalizeLinkHref('//cdn.example.com/a'),
      'https://cdn.example.com/a',
    );
  });

  test('rejects unsafe or malformed links', () {
    expect(isValidLinkHref('javascript:alert(1)'), isFalse);
    expect(isValidLinkHref('data:text/html,hello'), isFalse);
    expect(isValidLinkHref('https://'), isFalse);
    expect(isValidLinkHref('https://example.com/a b'), isFalse);
    expect(isValidLinkHref('hi@example.com'), isFalse);
    expect(isValidLinkHref(''), isFalse);
    expect(isValidLinkHref('https://example.com/a b'), isFalse);
  });

  test('accepts normal web, mail, phone and in-site links', () {
    expect(isValidLinkHref('https://example.com/path?q=1#top'), isTrue);
    expect(isValidLinkHref('http://localhost:8090'), isTrue);
    expect(isValidLinkHref('mailto:hi@example.com'), isTrue);
    expect(isValidLinkHref('tel:+8613800000000'), isTrue);
    expect(isValidLinkHref('/archives/hello'), isTrue);
    expect(isValidLinkHref('#comments'), isTrue);
  });
}
