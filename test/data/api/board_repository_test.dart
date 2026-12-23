import 'dart:async';
import 'dart:convert';

import 'package:bazaar_kiosk/data/api/api_client.dart';
import 'package:bazaar_kiosk/data/repositories/board_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('6자리 코드로 연결하고 재시작 후 토큰을 복원한다', () async {
    final api = ApiClient(
      httpClient: MockClient((req) async {
        if (req.url.path == '/boards/connect') {
          expect(jsonDecode(req.body), {'boothCode': '012345'});
          expect(req.headers['Authorization'], isNull);
          return http.Response('{"token":"device","boothId":23}', 200);
        }
        expect(req.url.path, '/boards/me');
        expect(req.headers['Authorization'], 'Board device');
        return http.Response('{}', 200);
      }),
    );
    final board = BoardRepository(api);
    await expectLater(board.connect('123'), throwsFormatException);
    expect(await board.connect('012345'), 23);
    final restored = BoardRepository(api);
    await restored.snapshot();
    expect(restored.connection, BoardConnection.connected);
  });

  for (final entry in {
    'BOARD_REPLACED': BoardConnection.replaced,
    'TOKEN_EXPIRED': BoardConnection.expired,
    'UNAUTHORIZED': BoardConnection.disconnected,
  }.entries) {
    test('${entry.key}이면 토큰을 지우고 상태를 전달한다', () async {
      FlutterSecureStorage.setMockInitialValues({'board_device_token': 'old'});
      final api = ApiClient(
        httpClient: MockClient(
          (_) async => http.Response(jsonEncode({'code': entry.key}), 401),
        ),
      );
      final board = BoardRepository(api);
      await expectLater(board.snapshot(), throwsA(isA<ApiException>()));
      expect(board.connection, entry.value);
      final restarted = BoardRepository(api);
      await restarted.restore();
      expect(restarted.connection, BoardConnection.disconnected);
    });
  }

  test('교체 전 요청의 늦은 401은 새 토큰을 지우지 않는다', () async {
    FlutterSecureStorage.setMockInitialValues({'board_device_token': 'old'});
    final board = BoardRepository(
      ApiClient(
        httpClient: MockClient(
          (_) async => http.Response('{"token":"new","boothId":2}', 200),
        ),
      ),
    );
    final started = Completer<void>();
    final reply = Completer<void>();
    final pending = board.authenticated((headers) {
      expect(headers['Authorization'], 'Board old');
      started.complete();
      return reply.future;
    });
    await started.future;
    await board.connect('123456');
    final checked = expectLater(pending, throwsA(isA<ApiException>()));
    reply.completeError(
      const ApiException(statusCode: 401, code: 'BOARD_REPLACED', message: ''),
    );
    await checked;
    expect(
      await board.authenticated((h) async => h['Authorization']),
      'Board new',
    );
  });
}
