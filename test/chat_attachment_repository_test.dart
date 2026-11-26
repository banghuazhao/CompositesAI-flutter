import 'dart:async';

import 'package:data/chat/chat_repository_imp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:infrastructure/api_environment.dart';
import 'package:infrastructure/authenticated_http_client.dart';
import 'package:infrastructure/token_provider.dart';

class _UploadEnvironment extends APIEnvironment {
  final lookupStarted = Completer<void>();
  final baseUrl = Completer<String>();

  @override
  Future<String> getBaseUrl() {
    lookupStarted.complete();
    return baseUrl.future;
  }
}

class _UploadTokenProvider extends TokenProvider {
  String token = 'session-a';

  @override
  Future<String?> getToken() async => token;
}

void main() {
  test('upload does not send the previous account file after a session change',
      () async {
    final environment = _UploadEnvironment();
    final tokens = _UploadTokenProvider();
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response('{"id":"uploaded"}', 201);
    });
    addTearDown(client.close);
    final repository = ChatRepositoryImpl(
      authClient: AuthenticatedHttpClient(client, tokens),
      apiEnvironment: environment,
      tokenProvider: tokens,
    );

    final upload = repository.uploadChatFile(
      name: 'account-a.txt',
      size: 3,
      bytes: [1, 2, 3],
    );
    await environment.lookupStarted.future;
    tokens.token = 'session-b';
    final mismatch = expectLater(
      upload,
      throwsA(isA<AuthenticatedSessionChangedException>()),
    );
    environment.baseUrl.complete('https://example.test/api/v1');

    await mismatch;
    expect(requests, isEmpty);
  });
}
