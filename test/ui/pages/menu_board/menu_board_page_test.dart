import 'dart:async';
import 'dart:convert';

import 'package:bazaar_kiosk/data/api/api_client.dart';
import 'package:bazaar_kiosk/data/repositories/board_repository.dart';
import 'package:bazaar_kiosk/ui/pages/menu_board/menu_board_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  Future<void> show(WidgetTester tester, MockClient client) async {
    final api = ApiClient(httpClient: client);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => BoardRepository(api),
        child: const MaterialApp(home: MenuBoardPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('부스 코드의 앞자리 0을 유지하고 중복 연결을 막는다', (tester) async {
    final reply = Completer<http.Response>();
    var calls = 0;
    await show(
      tester,
      MockClient((req) async {
        calls++;
        expect(req.url.path, '/boards/connect');
        expect(jsonDecode(req.body), {'boothCode': '012345'});
        return reply.future;
      }),
    );
    final button = find.widgetWithText(FilledButton, '연결하기');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    for (final digit in '012346'.split('')) {
      await tester.tap(find.widgetWithText(OutlinedButton, digit));
      await tester.pump();
    }
    await tester.tap(find.byTooltip('한 자리 지우기'));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, '5'));
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '연결 중…'))
          .onPressed,
      isNull,
    );
    reply.complete(http.Response('{"token":"device","boothId":23}', 200));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('부스에 연결됐어요'), findsOneWidget);
  });
  for (final entry in {400: '숫자 6자리', 404: '부스를 찾을 수', 429: '잠시 후'}.entries) {
    testWidgets('${entry.key} 응답 후 입력을 다시 받는다', (tester) async {
      await show(
        tester,
        MockClient((_) async => http.Response('{}', entry.key)),
      );
      await tester.enterText(find.byType(TextField), '012345');
      await tester.pump();
      await tester.tap(find.text('연결하기'));
      await tester.pumpAndSettle();
      expect(find.textContaining(entry.value), findsOneWidget);
      await tester.tap(find.text('전체 지우기'));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
    });
  }
  testWidgets('저장된 기기의 연결 화면을 건너뛴다', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'board_device_token': 'old'});
    await show(
      tester,
      MockClient((_) async => throw StateError('unexpected connect')),
    );
    expect(find.text('부스에 연결됐어요'), findsOneWidget);
  });
}
