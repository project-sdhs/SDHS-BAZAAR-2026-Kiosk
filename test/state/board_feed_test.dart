import 'dart:async';
import 'dart:convert';

import 'package:bazaar_kiosk/data/api/api_client.dart';
import 'package:bazaar_kiosk/data/repositories/board_repository.dart';
import 'package:bazaar_kiosk/state/board_feed.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class TestApi extends ApiClient {
  final requests = <Map<String, String>>[];
  StreamController<List<int>>? stream;
  int snapshots = 0;
  bool fail = false;
  bool failSnapshot = false;
  bool replaced = false;
  @override
  Future<Stream<List<int>>> openBoardStream({
    required Map<String, String> headers,
    required Future<void> abort,
  }) async {
    requests.add(headers);
    if (replaced) {
      throw const ApiException(
        statusCode: 401,
        code: 'BOARD_REPLACED',
        message: '',
      );
    }
    if (fail) throw const FormatException('offline');
    final current = StreamController<List<int>>();
    stream = current;
    abort.then((_) {
      if (!current.isClosed) current.close();
    });
    return current.stream;
  }

  @override
  Future<Object?> get(
    String path, {
    Map<String, String>? query,
    Map<String, String>? headers,
  }) async {
    if (failSnapshot) throw const FormatException('offline');
    return {'revision': ++snapshots};
  }

  @override
  Future<Object?> post(String path, {Object? body}) async => {
    'token': 'new',
    'boothId': 2,
  };
  void emit(String text) => stream!.add(utf8.encode(text));
}

void main() {
  test('SSE 조각, CRLF, 주석, id 체크포인트와 미완료 이벤트를 처리한다', () async {
    final bytes = utf8.encode(
      ':ping\r\n\r\nid: start\r\n\r\nid: a\nevent: menu.updated\ndata: 한글\n\nid: incomplete',
    );
    expect(
      await boardFrames(Stream.fromIterable(bytes.map((b) => [b]))).toList(),
      [
        (id: 'start', event: '', hasData: false),
        (id: 'a', event: 'menu.updated', hasData: true),
      ],
    );
  });
  testWidgets('연속 실패, 최대 대기, 복구, 재전송 및 다른 기기 연결', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'board_device_token': 'old'});
    final api = TestApi()..fail = true;
    final repo = BoardRepository(api);
    final feed = BoardFeed(repo);
    await repo.restore();
    await tester.pump();
    var count = 1;
    for (final seconds in [3, 6, 12, 30, 30]) {
      await tester.pump(Duration(seconds: seconds - 1));
      expect(api.requests.length, count);
      await tester.pump(const Duration(seconds: 1));
      expect(api.requests.length, ++count);
    }
    api.fail = false;
    await tester.pump(const Duration(seconds: 30));
    api.emit('id: first\n\n');
    await tester.pump();
    expect(feed.snapshot, {'revision': 1});
    for (final event in [
      'menu.updated',
      'booth.status',
      'qr.reissued',
      'resync',
    ]) {
      api.emit('id: $event\nevent: $event\ndata: {}\n\n');
      await tester.pump();
    }
    expect(api.snapshots, 5);
    api.stream!.close();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(api.requests.last, {
      'Authorization': 'Board old',
      'Last-Event-ID': 'resync',
    });
    await repo.connect('123456');
    await tester.pump();
    expect(api.requests.last, {'Authorization': 'Board new'});
    expect(feed.snapshot, isNull);
    api.replaced = true;
    api.stream!.close();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(repo.connection, BoardConnection.replaced);
    final last = api.requests.length;
    await tester.pump(const Duration(minutes: 1));
    expect(api.requests.length, last);
    feed.dispose();
    repo.dispose();
  });
  testWidgets('종료 시 대기 중인 재시도를 취소한다', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'board_device_token': 'device'});
    final api = TestApi()..fail = true;
    final repo = BoardRepository(api);
    final feed = BoardFeed(repo);
    await repo.restore();
    await tester.pump();
    feed.dispose();
    await tester.pump(const Duration(minutes: 1));
    expect(api.requests.length, 1);
    repo.dispose();
  });
  testWidgets('전체 조회 실패 시 마지막으로 적용한 id부터 재전송을 요청한다', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'board_device_token': 'device'});
    final api = TestApi();
    final repo = BoardRepository(api);
    final feed = BoardFeed(repo);
    await repo.restore();
    await tester.pump();
    api.emit('id: applied\n\n');
    await tester.pump();
    expect(feed.snapshot, {'revision': 1});
    api.failSnapshot = true;
    api.emit('id: pending\nevent: resync\ndata: {}\n\n');
    await tester.pump(Duration.zero);
    await tester.pump(Duration.zero);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(
      api.requests.last['Last-Event-ID'],
      'applied',
      reason: [api.requests, feed.status, api.snapshots].toString(),
    );
    expect(feed.snapshot, {'revision': 1});
    feed.dispose();
    repo.dispose();
  });
}
