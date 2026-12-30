import 'dart:async';
import 'dart:convert';

import 'package:data/chat/chat_repository_imp.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_calculator_quantity.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:infrastructure/api_environment.dart';
import 'package:infrastructure/authenticated_http_client.dart';
import 'package:infrastructure/token_provider.dart';

const _baseUrl = 'https://example.test/api/v1';

class _Environment extends APIEnvironment {
  @override
  Future<String> getBaseUrl() async => _baseUrl;

  @override
  Future<String> getWebBaseUrl() async => 'https://example.test';
}

class _DeferredEnvironment extends APIEnvironment {
  final lookupStarted = Completer<void>();
  final baseUrl = Completer<String>();

  @override
  Future<String> getBaseUrl() {
    lookupStarted.complete();
    return baseUrl.future;
  }
}

class _Tokens extends TokenProvider {
  String token = 'account-a';

  @override
  Future<String?> getToken() async => token;
}

ChatRepositoryImpl _repository(
  http.Client client, {
  APIEnvironment? environment,
  _Tokens? tokenProvider,
}) {
  final tokens = tokenProvider ?? _Tokens();
  return ChatRepositoryImpl(
    authClient: AuthenticatedHttpClient(client, tokens),
    apiEnvironment: environment ?? _Environment(),
    tokenProvider: tokens,
  );
}

Message _turn(
  String id,
  String role, {
  String? parentId,
  List<String> childrenIds = const [],
}) =>
    Message.fromJson({
      'id': id,
      'role': role,
      'content': '$role $id',
      'parentId': parentId,
      'childrenIds': childrenIds,
    });

void main() {
  test('paged history and folder previews preserve explicit archive flags',
      () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/folders/')) {
        return http.Response(
            '[{"id":"lab","items":{"chats":[{"id":"preview","archived":true}]}}]',
            200);
      }
      expect(request.url, Uri.parse('$_baseUrl/chats/?page=2'));
      return http.Response(
          '[{"id":"a","archived":true},{"id":"b","archived":false},{"id":"c"}]',
          200);
    });
    addTearDown(client.close);
    final repository = _repository(client);
    final page = await repository.fetchChats(page: 2);
    expect(page.map((chat) => chat.archived), [true, false, null]);
    expect(
        (await repository.fetchFolders()).single.chats.single.archived, isTrue);
  });

  test('unreadable lists are not mistaken for an empty archive or folder',
      () async {
    var body = '[{}, null]';
    final client = MockClient((_) async => http.Response(body, 200));
    addTearDown(client.close);
    final repository = _repository(client);
    await expectLater(repository.fetchArchivedChats(), throwsFormatException);
    await expectLater(
        repository.fetchChatsByFolder('lab'), throwsFormatException);
    await expectLater(repository.fetchFolders(), throwsFormatException);
    body = '[]';
    expect(await repository.fetchArchivedChats(), isEmpty);
    expect(await repository.fetchFolders(), isEmpty);
  });

  test('share requests reject missing, malformed and non-segment IDs',
      () async {
    var body = '{"id":"public-id_2"}';
    final client = MockClient((request) async {
      expect(request.url, Uri.parse('$_baseUrl/chats/chat/share'));
      expect(request.method, 'POST');
      expect(request.headers['authorization'], 'Bearer account-a');
      return http.Response(body, 200);
    });
    addTearDown(client.close);
    final repository = _repository(client);
    final chat = Chat(id: 'chat', title: 'Study');
    expect(
        await repository.shareChat(chat), 'https://example.test/s/public-id_2');
    for (final id in ['', null, true, 'a/b', 'a?x=2', '#fragment', '..', ' ']) {
      body = jsonEncode({'id': id});
      await expectLater(repository.shareChat(chat), throwsFormatException);
    }
    body = '{"chat":{"id":"original-id"}}';
    await expectLater(repository.shareChat(chat), throwsFormatException);
    await expectLater(repository.shareChat(Chat(id: '../chat', title: '')),
        throwsFormatException);
  });

  test('a deferred share is never posted under a replacement account',
      () async {
    final environment = _DeferredEnvironment();
    final tokens = _Tokens();
    final client = MockClient((_) async => fail('Unexpected publication'));
    addTearDown(client.close);
    final repository = _repository(
      client,
      environment: environment,
      tokenProvider: tokens,
    );
    final request = repository.shareChat(Chat(id: 'chat', title: 'Study'));
    final rejected = expectLater(
        request, throwsA(isA<AuthenticatedSessionChangedException>()));
    await environment.lookupStarted.future;
    tokens.token = 'account-b';
    environment.baseUrl.complete(_baseUrl);
    await rejected;
  });

  test('saved calculator evidence stays with the original prompt text',
      () async {
    final prompt = Message(
      role: 'user',
      content: 'Thickness 1 mm\nStrength ratio 1.7',
      calculatorQuantities: const [
        ChatCalculatorQuantity(
            label: 'Strength ratio R', value: '1.7', unit: ''),
      ],
    );
    final history = prompt.toJson();
    final flat = prompt.toJson()..remove('calculator_evidence');
    final client = MockClient((_) async {
      return http.Response(
        jsonEncode({
          'chat': {
            'history': {
              'messages': {prompt.id: history},
            },
            'messages': [flat],
          },
        }),
        200,
      );
    });
    addTearDown(client.close);
    final repository = _repository(client);
    final chat = Chat(id: 'report', title: 'Report');

    final original = (await repository.fetchMessages(chat)).single;
    expect(original.calculatorQuantities.single.value, '1.7');

    flat['content'] = 'Thickness 2 mm\nStrength ratio 1.7';
    final edited = (await repository.fetchMessages(chat)).single;
    expect(edited.content, contains('Thickness 2 mm'));
    expect(edited.calculatorQuantities, isEmpty);

    final storedEdit =
        Message.fromJson({...history, 'content': edited.content});
    expect(storedEdit.calculatorQuantities, isEmpty);
    original.content = edited.content;
    expect(original.toJson().containsKey('calculator_evidence'), isFalse);
  });

  test('saved history round-trips sibling replies and their continuations',
      () async {
    final question = _turn('question', 'user', childrenIds: ['a', 'b']);
    final first = _turn('a', 'assistant', parentId: 'question', childrenIds: [
      'follow-up-a',
    ]);
    final second = _turn('b', 'assistant', parentId: 'question', childrenIds: [
      'follow-up-b',
    ]);
    final firstFollowUp = _turn('follow-up-a', 'user', parentId: 'a');
    final secondFollowUp = _turn('follow-up-b', 'user', parentId: 'b');
    final all = [question, first, firstFollowUp, second, secondFollowUp];
    final chat = Chat(id: 'chat-id', title: 'Layup comparison');
    var stored = <String, dynamic>{
      'history': {
        'currentId': firstFollowUp.id,
        'messages': {for (final turn in all) turn.id: turn.toJson()},
      },
      'messages': [question.toJson(), first.toJson(), firstFollowUp.toJson()],
    };
    final client = MockClient((request) async {
      expect(request.url, Uri.parse('$_baseUrl/chats/${chat.id}'));
      if (request.method == 'POST') {
        stored = (jsonDecode(request.body) as Map<String, dynamic>)['chat']
            as Map<String, dynamic>;
        return http.Response('', 204);
      }
      expect(request.method, 'GET');
      return http.Response(jsonEncode({'chat': stored}), 200);
    });
    addTearDown(client.close);
    final repository = _repository(client);

    final original = await repository.fetchChatHistory(chat);
    expect(original.activeMessages.map((turn) => turn.id), [
      question.id,
      first.id,
      firstFollowUp.id,
    ]);
    expect(original.messagesById.keys,
        unorderedEquals(all.map((turn) => turn.id)));

    await repository.persistChatHistory(
      ChatHistory(
        messages: original.messagesById.values,
        currentId: secondFollowUp.id,
        preferredChildren: {
          question.id: second.id,
          first.id: firstFollowUp.id,
          second.id: secondFollowUp.id,
        },
      ),
      chat,
      isActive: () => true,
    );

    final savedHistory = stored['history'] as Map<String, dynamic>;
    expect(savedHistory['currentId'], secondFollowUp.id);
    expect((savedHistory['messages'] as Map).keys,
        unorderedEquals(all.map((turn) => turn.id)));
    expect((stored['messages'] as List).map((turn) => (turn as Map)['id']), [
      question.id,
      second.id,
      secondFollowUp.id,
    ]);
    final reloaded = await repository.fetchChatHistory(chat);
    expect(reloaded.currentId, secondFollowUp.id);
    expect(reloaded.preferredChildren[first.id], firstFollowUp.id);
    expect(reloaded.pathTo(firstFollowUp.id).map((turn) => turn.id), [
      question.id,
      first.id,
      firstFollowUp.id,
    ]);
    expect((await repository.fetchMessages(chat)).map((turn) => turn.id), [
      question.id,
      second.id,
      secondFollowUp.id,
    ]);
  });

  test('creates a named chat with the provided prefix in one request',
      () async {
    const title = 'Branch of Layup comparison';
    final question = _turn('cloned-question', 'user');
    final answer = _turn('cloned-answer', 'assistant');
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode({'id': 'new-chat', 'title': title}), 201);
    });
    addTearDown(client.close);

    final created = await _repository(client).createChatBranch(
      title,
      [question, answer],
      isActive: () => true,
    );

    expect(created.id, 'new-chat');
    expect(created.title, title);
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url, Uri.parse('$_baseUrl/chats/new'));
    expect(request.headers['authorization'], 'Bearer account-a');
    final data = (jsonDecode(request.body) as Map<String, dynamic>)['chat']
        as Map<String, dynamic>;
    expect(data['title'], title);
    final history = data['history'] as Map<String, dynamic>;
    expect(history['currentId'], answer.id);
    final messages = history['messages'] as Map<String, dynamic>;
    expect(messages.keys, [question.id, answer.id]);
    expect((messages[question.id] as Map)['childrenIds'], [answer.id]);
    expect((messages[answer.id] as Map)['parentId'], question.id);
    expect(data['messages'], [messages[question.id], messages[answer.id]]);
  });

  test('does not send a conversation prefix under a different account',
      () async {
    final environment = _DeferredEnvironment();
    final tokens = _Tokens();
    final client = MockClient((request) async {
      fail(
          'A branch request was sent under ${request.headers['authorization']}');
    });
    addTearDown(client.close);
    final repository = _repository(
      client,
      environment: environment,
      tokenProvider: tokens,
    );
    final branch = repository.createChatBranch(
      'Branch of private chat',
      [_turn('cloned-private-question', 'user')],
      isActive: () => true,
    );
    final rejected = expectLater(
      branch,
      throwsA(isA<AuthenticatedSessionChangedException>()),
    );

    await environment.lookupStarted.future;
    tokens.token = 'account-b';
    environment.baseUrl.complete(_baseUrl);

    await rejected;
  });
}
