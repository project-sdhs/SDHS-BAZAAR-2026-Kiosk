import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/router/app_router.dart';
import 'core/router/routes.dart';
import 'core/theme/app_theme.dart';
import 'data/api/api_client.dart';
import 'state/board_feed.dart';
import 'data/repositories/board_repository.dart';

/// 키오스크 앱의 뿌리 위젯: 테마, 라우터, 공용 객체(Provider)를 연결합니다.
class BazaarKioskApp extends StatefulWidget {
  const BazaarKioskApp({super.key, this.initialLocation = Routes.menuBoard});

  /// 처음 보여줄 경로. 테스트에서 특정 화면부터 시작할 때만 바꿉니다.
  final String initialLocation;

  @override
  State<BazaarKioskApp> createState() => _BazaarKioskAppState();
}

class _BazaarKioskAppState extends State<BazaarKioskApp> {
  late final GoRouter _router = createAppRouter(
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiClient>(
          create: (_) => ApiClient(),
          dispose: (_, client) => client.close(),
        ),
        ChangeNotifierProvider<BoardRepository>(
          create: (context) => BoardRepository(context.read<ApiClient>()),
        ),
        ChangeNotifierProvider<BoardFeed>(
          lazy: false,
          create: (context) {
            final board = context.read<BoardRepository>();
            final feed = BoardFeed(board);
            board.restore().catchError((Object error) {
              debugPrint('메뉴판 기기 인증을 복원할 수 없어요.');
            });
            return feed;
          },
        ),
      ],
      child: MaterialApp.router(
        title: '디지텍 바자회 키오스크',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: _router,
      ),
    );
  }
}
