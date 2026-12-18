import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:asksam/app_state.dart';
import 'package:asksam/models.dart';
import 'package:asksam/services/ai_memory.dart';
import 'package:asksam/services/auth_service.dart';
import 'package:asksam/services/chat_store.dart';
import 'package:asksam/services/settings_controller.dart';

/// In-memory stand-in so the test does not need path_provider.
class _FakeChatStore implements ChatStore {
  final Map<String, Map<String, ChatSession>> data = {};
  int deleteAllCalls = 0;
  final List<String> deletedFor = [];

  @override
  Future<List<ChatSession>> load(String uid) async =>
      (data[uid] ?? {}).values.toList();

  @override
  Future<void> save(String uid, ChatSession session) async {
    (data[uid] ??= {})[session.id] = session;
  }

  @override
  Future<void> delete(String uid, String sessionId) async {
    data[uid]?.remove(sessionId);
  }

  @override
  Future<void> deleteAll(String uid) async {
    deleteAllCalls++;
    deletedFor.add(uid);
    data.remove(uid);
  }

  @override
  Future<void> rename(String uid, String sessionId, String title) async {}
}

ChatMessage _user(String text) => ChatMessage(
  id: text.hashCode.toString(),
  role: 'user',
  text: text,
  createdAt: DateTime(2026, 11, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('local account deletion removes the account and session', () async {
    final auth = LocalAuthService();
    await auth.signUp('Test User', 'test@example.com', 'Secret123!');
    expect(await auth.restore(), isNotNull);

    await auth.deleteAccount();

    expect(await auth.restore(), isNull);
    final again = LocalAuthService();
    await expectLater(
      again.signIn('test@example.com', 'Secret123!'),
      throwsA(isA<AuthException>()),
    );
  });

  test('deleting the account wipes chats and AI memory first', () async {
    final prefs = await SharedPreferences.getInstance();
    final auth = LocalAuthService();
    final user = await auth.signUp(
      'Test User',
      'wipe@example.com',
      'Secret123!',
    );
    final store = _FakeChatStore();
    final state = AppState(
      settings: SettingsController(prefs),
      auth: auth,
      store: store,
    );
    state.user = user;

    await store.save(
      user.uid,
      ChatSession(
        id: 's1',
        title: 'Eye pain',
        createdAt: DateTime(2026, 11, 1),
        updatedAt: DateTime(2026, 11, 1),
        messages: [_user('Macho yanauma')],
      ),
    );
    await AiMemoryStore.instance.record(user.uid, [_user('Macho yanauma')]);
    expect(await AiMemoryStore.instance.loadFacts(user.uid), isNotEmpty);

    await state.deleteAccount();

    expect(store.deleteAllCalls, 1);
    expect(store.deletedFor, [user.uid]);
    expect(state.user, isNull);
    expect(await AiMemoryStore.instance.loadFacts(user.uid), isEmpty);
    expect(await auth.restore(), isNull);
  });
}
