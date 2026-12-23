import 'dart:async';
import 'dart:convert';

import 'package:bazaar_kiosk/data/api/api_client.dart';
import 'package:bazaar_kiosk/data/repositories/board_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('연결 코드는 앞자리 0을 보존하고 기기 토큰은 인증 헤더로만 전달한다', () async {
    final repo = BoardRepository(
      ApiClient(
        httpClient: MockClient((req) async {
          if (req.url.path == '/boards/connect') {
            expect(req.method, 'POST');
            expect(jsonDecode(req.body), {'boothCode': '012345'});
            expect(req.headers['Authorization'], isNull);
            return http.Response('{"token":"test-token","boothId":23}', 200);
          }
          expect(req.url.path, '/boards/me');
          expect(req.headers['Authorization'], 'Board test-token');
          return http.Response('{"booth":{"id":23},"menus":[]}', 200);
        }),
      ),
    );
    final token = await repo.connect('012345');
    expect((await repo.snapshot(token))['menus'], isEmpty);
  });

  test('SSE는 주석과 모르는 이벤트를 무시하고 메뉴·상태·QR 변경 시 갱신한다', () async {
    final repo = BoardRepository(
      ApiClient(
        httpClient: MockClient((req) async {
          expect(req.url.path, '/boards/me/stream');
          expect(req.headers['Authorization'], 'Board test-token');
          expect(req.headers['Accept'], 'text/event-stream');
          return http.Response(
            ':ping\n\nevent: ignore\ndata: {}\n\nevent: menu.updated\ndata: {}\n\nevent: booth.status\ndata: {}\n\nevent: qr.reissued\ndata: {}\n\n',
            200,
          );
        }),
      ),
    );
    expect(
      await repo.changes('test-token', Completer<void>().future).length,
      4,
    );
  });

  test('교체된 기기의 스트림 응답은 BOARD_REPLACED로 전달한다', () async {
    final repo = BoardRepository(
      ApiClient(
        httpClient: MockClient(
          (_) async => http.Response('{"code":"BOARD_REPLACED"}', 401),
        ),
      ),
    );
    await expectLater(
      repo.changes('old', Completer<void>().future),
      emitsError(
        isA<ApiException>().having((e) => e.code, 'code', 'BOARD_REPLACED'),
      ),
    );
  });
}
