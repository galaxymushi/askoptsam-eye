import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:asksam/models.dart';
import 'package:asksam/services/chat_store.dart';
import 'package:asksam/services/local_cipher.dart';

/// Points path_provider at a temp folder so the real file-backed store runs.
class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

/// In-memory keystore so encryption runs in a plain unit test.
class _MemoryKeystore extends FlutterSecureStorage {
  final Map<String, String> values = {};

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];
}

ChatSession _session({String id = 's1', String text = 'Macho yanauma'}) =>
    ChatSession(
      id: id,
      title: text,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
      messages: [
        ChatMessage(
          id: 'm1',
          role: 'user',
          text: text,
          createdAt: DateTime(2026, 12, 1),
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late LocalChatStore store;

  String pathFor(String uid) {
    final safe = base64Url.encode(utf8.encode(uid)).replaceAll('=', '');
    return '${dir.path}${Platform.pathSeparator}asksam_chats_$safe.json';
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('asksam_chat_store_');
    PathProviderPlatform.instance = _FakePathProvider(dir.path);
    store = LocalChatStore(cipher: LocalCipher(storage: _MemoryKeystore()));
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('chat history is written encrypted and reads back intact', () async {
    const uid = 'user-1';
    await store.save(uid, _session());

    final onDisk = await File(pathFor(uid)).readAsString();
    expect(onDisk.startsWith(LocalCipher.prefix), isTrue);
    expect(onDisk.contains('Macho yanauma'), isFalse);
    expect(onDisk.contains('"id":"s1"'), isFalse);

    final loaded = await store.load(uid);
    expect(loaded, hasLength(1));
    expect(loaded.single.messages.single.text, 'Macho yanauma');
  });

  test('history written by an older build is still readable', () async {
    const uid = 'user-2';
    final legacy = jsonEncode({_session().id: _session().toMap()});
    await File(pathFor(uid)).writeAsString(legacy);

    final loaded = await store.load(uid);
    expect(loaded, hasLength(1));

    // The next write upgrades the file to the encrypted format.
    await store.rename(uid, 's1', 'Jina jipya');
    final onDisk = await File(pathFor(uid)).readAsString();
    expect(onDisk.startsWith(LocalCipher.prefix), isTrue);
    expect((await store.load(uid)).single.title, 'Jina jipya');
  });

  test('a tampered file reads as empty instead of crashing', () async {
    const uid = 'user-3';
    await store.save(uid, _session());
    final file = File(pathFor(uid));
    final bytes = base64Decode(
      (await file.readAsString()).substring(LocalCipher.prefix.length),
    );
    bytes[bytes.length - 1] ^= 0xFF;
    await file.writeAsString('${LocalCipher.prefix}${base64Encode(bytes)}');

    expect(await store.load(uid), isEmpty);
  });

  test('deleting all chats leaves no message text on disk', () async {
    const uid = 'user-4';
    await store.save(uid, _session());
    await store.deleteAll(uid);

    final onDisk = await File(pathFor(uid)).readAsString();
    expect(onDisk.contains('Macho yanauma'), isFalse);
    expect(await store.load(uid), isEmpty);
  });
}
