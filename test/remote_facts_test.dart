import 'package:flutter_test/flutter_test.dart';

import 'package:asksam/content/eye_facts.dart';
import 'package:asksam/services/remote_facts_service.dart';

EyeFact _bundled(String id) => EyeFact(
  id: id,
  art: FactArt.eye,
  titleSw: 'SW $id',
  titleEn: 'EN $id',
  bodySw: 'Mwili $id',
  bodyEn: 'Body $id',
  tipSw: 'Kidokezo $id',
  tipEn: 'Tip $id',
);

Map<String, dynamic> _remoteFact(String id, {String? imageUrl}) {
  final fact = <String, dynamic>{
    'id': id,
    'titleSw': 'SW mpya $id',
    'titleEn': 'EN new $id',
    'bodySw': 'Mwili mpya $id',
    'bodyEn': 'New body $id',
    'tipSw': 'Kidokezo kipya',
    'tipEn': 'New tip',
  };
  if (imageUrl != null) fact['imageUrl'] = imageUrl;
  return fact;
}

void main() {
  test('manifest hides bundled facts and appends new remote facts', () {
    final merged = RemoteFactsService.mergeManifest(
      [_bundled('a'), _bundled('b')],
      {
        'hidden': ['a'],
        'facts': [_remoteFact('c', imageUrl: 'https://example.org/c.jpg')],
      },
    );

    expect(merged.map((f) => f.id), ['b', 'c']);
    expect(merged.last.titleSw, 'SW mpya c');
    expect(merged.last.imageUrl, 'https://example.org/c.jpg');
  });

  test('remote fact with a bundled id replaces it in place', () {
    final merged = RemoteFactsService.mergeManifest(
      [_bundled('a'), _bundled('b')],
      {
        'facts': [_remoteFact('b')],
      },
    );

    expect(merged.map((f) => f.id), ['a', 'b']);
    expect(merged[1].titleEn, 'EN new b');
  });

  test('invalid entries are skipped and empty result falls back', () {
    final merged = RemoteFactsService.mergeManifest(
      [_bundled('a')],
      {
        'hidden': ['a'],
        'facts': [
          {'id': 'broken'},
          _remoteFact('ok', imageUrl: 'not-a-url'),
        ],
      },
    );

    // The hidden bundled fact is gone, the valid remote one remains and
    // its non-http imageUrl is dropped.
    expect(merged.map((f) => f.id), ['ok']);
    expect(merged.single.imageUrl, isNull);

    final fallback = RemoteFactsService.mergeManifest(
      [_bundled('a')],
      {
        'hidden': ['a'],
        'facts': [],
      },
    );
    expect(fallback.map((f) => f.id), ['a']);
  });

  test('null manifest returns bundled facts unchanged', () {
    final bundled = [_bundled('a')];
    expect(RemoteFactsService.mergeManifest(bundled, null).single.id, 'a');
  });
}
