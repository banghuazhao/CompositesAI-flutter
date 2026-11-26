import 'dart:async';
import 'dart:convert';

import 'package:data/chat/chat_repository_imp.dart';
import 'package:data/chat/chat_socket_session.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:domain/common/domain_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:infrastructure/api_environment.dart';
import 'package:infrastructure/authenticated_http_client.dart';
import 'package:infrastructure/token_provider.dart';

class _Environment extends APIEnvironment {
  @override
  Future<String> getWebBaseUrl() async => 'https://example.test';
}

class _Token extends TokenProvider {
  @override
  Future<String?> getToken() async => 'test-session';
}

class _Socket extends Fake implements ChatSocketSession {
  final listening = Completer<void>();
  late final controller = StreamController<Map<String, dynamic>>.broadcast(
    onListen: () => listening.complete(),
  );
  bool closed = false;

  @override
  String get sessionId => 'socket-session';

  @override
  Stream<Map<String, dynamic>> get events => controller.stream;

  @override
  Future<void> close() async {
    closed = true;
    if (!controller.isClosed) await controller.close();
  }

  void emit(Map<String, dynamic> data, {String chatId = 'chat-1'}) {
    controller.add({
      'chat_id': chatId,
      'message_id': 'message-1',
      'data': data,
    });
  }
}

class _Fixture {
  final socket = _Socket();
  final requests = <http.Request>[];
  final requestStarted = Completer<void>();
  final kickoff = Completer<http.Response>();
  late final ChatRepositoryImpl repository;

  _Fixture() {
    final token = _Token();
    repository = ChatRepositoryImpl(
      authClient: AuthenticatedHttpClient(MockClient((request) async {
        requests.add(request);
        return http.Response('{"status":true}', 200);
      }), token),
      apiEnvironment: _Environment(),
      tokenProvider: token,
      streamClientFactory: () => MockClient((request) async {
        requestStarted.complete();
        return kickoff.future;
      }),
      connectSocketSession: ({required webBaseUri, required token}) async =>
          socket,
    );
  }

  Stream<ChatStreamEvent> stream({bool toolChat = true}) =>
      repository.sendMessages(
        [Message(role: 'user', content: 'Question')],
        Chat(id: 'chat-1', title: 'Question'),
        'message-1',
        toolIds: toolChat ? ['tool-1'] : [],
      );

  void respond({String taskId = 'task-1'}) {
    kickoff.complete(http.Response(
      jsonEncode({'status': true, 'task_id': taskId}),
      200,
      headers: {'content-type': 'application/json'},
    ));
  }
}

class _StreamingClient extends http.BaseClient {
  final response = StreamController<List<int>>();
  final started = Completer<void>();
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    started.complete();
    return http.StreamedResponse(response.stream, 200,
        headers: {'content-type': 'text/event-stream'});
  }

  @override
  void close() {
    closed = true;
    unawaited(response.close());
  }
}

void main() {
  test('stopping a tool response cancels its authenticated backend task',
      () async {
    final fixture = _Fixture();
    final subscription = fixture.stream().listen((_) {});
    fixture.respond(taskId: 'task/one');
    await fixture.socket.listening.future;

    await subscription.cancel().timeout(const Duration(seconds: 2));

    expect(fixture.requests, hasLength(1));
    expect(fixture.requests.single.method, 'POST');
    expect(fixture.requests.single.url.pathSegments,
        ['api', 'tasks', 'stop', 'task/one']);
    expect(fixture.requests.single.headers['Authorization'],
        'Bearer test-session');
    expect(fixture.socket.closed, true);
  });

  test('Stop before kickoff still cancels the task returned later', () async {
    final fixture = _Fixture();
    final subscription = fixture.stream().listen((_) {});
    await fixture.requestStarted.future;
    final cancellation = subscription.cancel();
    fixture.respond();

    await cancellation.timeout(const Duration(seconds: 2));

    expect(fixture.requests, hasLength(1));
    expect(fixture.requests.single.url.path, '/api/tasks/stop/task-1');
    expect(fixture.socket.closed, true);
  });

  test('a paused response can still stop and close its transport', () async {
    final fixture = _Fixture();
    final subscription = fixture.stream().listen((_) {});
    fixture.respond();
    await fixture.socket.listening.future;
    subscription.pause();

    await subscription.cancel().timeout(const Duration(seconds: 2));

    expect(fixture.requests.single.url.path, '/api/tasks/stop/task-1');
    expect(fixture.socket.closed, true);
  });

  test('completed tool response does not cancel its backend task', () async {
    final fixture = _Fixture();
    final result = fixture.stream().toList();
    fixture.respond();
    await fixture.socket.listening.future;
    fixture.socket.emit({
      'type': 'chat:completion',
      'data': {'content': 'Finished answer', 'done': true},
    });

    expect((await result).single.content, 'Finished answer');
    expect(fixture.requests, isEmpty);
    expect(fixture.socket.closed, true);
  });

  test('matching task-cancelled event ends the response without another Stop',
      () async {
    final fixture = _Fixture();
    final result = fixture.stream().toList();
    fixture.respond();
    await fixture.socket.listening.future;
    fixture.socket.emit({'type': 'task-cancelled'}, chatId: 'another-chat');
    fixture.socket.emit({'type': 'task-cancelled'});

    expect((await result).single.cancelled, true);
    expect(fixture.requests, isEmpty);
    expect(fixture.socket.closed, true);
  });

  test('ordinary streaming completes without a backend Stop request', () async {
    final fixture = _Fixture();
    final result = fixture.stream(toolChat: false).toList();
    fixture.kickoff.complete(http.Response(
      'data: {"choices":[{"delta":{"content":"Answer"}}]}\n\n'
      'data: [DONE]\n\n',
      200,
      headers: {'content-type': 'text/event-stream'},
    ));

    expect((await result).single.content, 'Answer');
    expect(fixture.requests, isEmpty);
    expect(fixture.socket.closed, false);
  });

  test('HTTP query quota carries a reset while a bare 429 stays transient',
      () async {
    final quotaFixture = _Fixture();
    final quotaResult = quotaFixture.stream(toolChat: false).toList();
    final beforeResponse = DateTime.now();
    quotaFixture.kickoff.complete(http.Response(
      '{"detail":{"code":"QUERY_LIMIT_EXCEEDED","query_limit":20,'
      '"query_reset_time":1800,"message":"Query allowance reached"}}',
      429,
    ));
    await expectLater(
      quotaResult,
      throwsA(isA<ChatQuotaException>()
          .having((error) => error.kind, 'kind', ChatQuotaKind.queries)
          .having((error) => error.limit, 'limit', 20)
          .having((error) => error.resetAt?.isAfter(beforeResponse), 'future',
              true)),
    );
    expect(quotaFixture.requests, isEmpty);

    final rateFixture = _Fixture();
    final rateResult = rateFixture.stream(toolChat: false).toList();
    rateFixture.kickoff.complete(http.Response('Too many requests', 429));
    await expectLater(
      rateResult,
      throwsA(allOf(
          isA<TooManyRequestsException>(), isNot(isA<ChatQuotaException>()))),
    );
    expect(rateFixture.requests, isEmpty);
  });

  test('SSE carries a typed quota failure and any partial answer', () async {
    final fixture = _Fixture();
    final result = fixture.stream(toolChat: false).toList();
    fixture.kickoff.complete(http.Response(
      'data: {"type":"chat:completion","data":{"content":"Partial answer",'
      '"done":true,"error":{"code":"TOKEN_LIMIT_EXCEEDED","token_limit":1000,'
      '"daily_token_count":1200,"token_reset_at":1795737600}}}\n\n',
      200,
      headers: {'content-type': 'text/event-stream'},
    ));

    final event = (await result).single;
    expect(event.content, 'Partial answer');
    expect(event.replacesContent, isTrue);
    expect(event.quotaError?.kind, ChatQuotaKind.tokens);
    expect(event.quotaError?.used, 1200);
    expect(event.quotaError?.resetAt?.millisecondsSinceEpoch, 1795737600000);
    expect(fixture.requests, isEmpty);
  });

  test('socket quota warning does not stop a successful answer', () async {
    final fixture = _Fixture();
    final result = fixture.stream().toList();
    fixture.respond();
    await fixture.socket.listening.future;
    fixture.socket.emit({
      'type': 'token:limit',
      'data': {
        'code': 'TOKEN_LIMIT_EXCEEDED',
        'token_limit': 1000,
        'daily_token_count': 1200,
        'token_reset_at': 1795737600,
      },
    });
    fixture.socket.emit({
      'type': 'chat:completion',
      'data': {'content': 'Finished answer', 'done': true},
    });

    final events = await result;
    expect(events.first.quotaNotice?.kind, ChatQuotaKind.tokens);
    expect(events.first.quotaError, isNull);
    expect(events.last.content, 'Finished answer');
    expect(fixture.requests, isEmpty);
  });

  test('ordinary streaming Stop closes its HTTP transport without a task',
      () async {
    final token = _Token();
    final requests = <http.Request>[];
    final client = _StreamingClient();
    final repository = ChatRepositoryImpl(
      authClient: AuthenticatedHttpClient(MockClient((request) async {
        requests.add(request);
        return http.Response('', 200);
      }), token),
      apiEnvironment: _Environment(),
      tokenProvider: token,
      streamClientFactory: () => client,
    );
    final subscription = repository.sendMessages(
      [Message(role: 'user', content: 'Question')],
      Chat(id: 'chat-1', title: 'Question'),
      'message-1',
    ).listen((_) {});
    await client.started.future;

    await subscription.cancel().timeout(const Duration(seconds: 2));

    expect(client.closed, true);
    expect(requests, isEmpty);
  });
}
