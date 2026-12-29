import 'dart:async';
import 'dart:convert';

import 'package:bazaar_kiosk/data/api/api_client.dart';
import 'package:bazaar_kiosk/data/repositories/board_repository.dart';
import 'package:bazaar_kiosk/state/board_feed.dart';
import 'package:bazaar_kiosk/ui/pages/menu_board/menu_board_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StreamApi extends ApiClient {
  final first = StreamController<List<int>>();
  final second = StreamController<List<int>>();
  final reconnect = Completer<Stream<List<int>>>();
  int attempts = 0;
  bool paused = false;
  @override
  Future<Stream<List<int>>> openBoardStream({
    required Map<String, String> headers,
    required Future<void> abort,
  }) async {
    switch (++attempts) {
      case 1:
        return first.stream;
      case 2:
        return reconnect.future;
      default:
        throw const ApiException(
          statusCode: 401,
          code: 'BOARD_REPLACED',
          message: '',
        );
    }
  }

  @override
  Future<Object?> get(
    String path, {
    Map<String, String>? query,
    Map<String, String>? headers,
  }) async => {
    'booth': {
      'name': '타코야끼',
      'status': 'open',
      'class': {'name': '2학년 3반'},
      'location': {'label': '신관 2층 복도'},
      'closeTime': '15:00',
    },
    'menus': [],
    'orderingPaused': paused,
  };
}

void main() {
  testWidgets('재시도 중 안내를 유지하고 복구·교체·코드 재입력으로 전환한다', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'board_device_token': 'device'});
    final api = _StreamApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => BoardRepository(api)),
          ChangeNotifierProvider(
            create: (context) => BoardFeed(context.read<BoardRepository>()),
            lazy: false,
          ),
        ],
        child: const MaterialApp(home: MenuBoardPage()),
      ),
    );
    await tester.pumpAndSettle();
    api.first.add(utf8.encode('id: start\n\n'));
    await tester.pumpAndSettle();
    expect(find.text('타코야끼'), findsOneWidget);
    for (final label in ['운영 중', '2학년 3반', '신관 2층 복도', '15:00 마감']) {
      expect(find.text(label), findsOneWidget);
    }
    api.paused = true;
    api.first.add(utf8.encode('id: pause\nevent: booth.status\ndata: {}\n\n'));
    await tester.pumpAndSettle();
    expect(find.text('주문 일시 정지'), findsOneWidget);
    expect(find.text('운영 중'), findsOneWidget);
    await api.first.close();
    await tester.pumpAndSettle();
    expect(find.text('메뉴판 연결이 끊겼어요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(api.attempts, 2);
    expect(find.text('메뉴판 연결이 끊겼어요'), findsOneWidget);
    api.reconnect.complete(api.second.stream);
    api.second.add(utf8.encode('id: restored\n\n'));
    await tester.pumpAndSettle();
    expect(find.text('타코야끼'), findsOneWidget);
    await api.second.close();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('다른 기기가 연결됐어요'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(api.attempts, 3);
    expect(
      await const FlutterSecureStorage().read(key: 'board_device_token'),
      isNull,
    );
    await tester.tap(find.text('부스 코드 입력'));
    await tester.pumpAndSettle();
    expect(find.text('연결하기'), findsOneWidget);
    api.close();
  });
}
