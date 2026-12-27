import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/kiosk_fullscreen.dart';
import '../../../data/repositories/board_repository.dart';
import '../board_connect/board_connect_form.dart';

class MenuBoardPage extends StatefulWidget {
  const MenuBoardPage({super.key});
  @override
  State<MenuBoardPage> createState() => _MenuBoardPageState();
}

class _MenuBoardPageState extends State<MenuBoardPage>
    with WidgetsBindingObserver {
  late Future<void> restore;
  @override
  void initState() {
    super.initState();
    restore = context.read<BoardRepository>().restore();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_keepAwake(true));
  }

  Future<void> _keepAwake(bool enable) async {
    try {
      await WakelockPlus.toggle(enable: enable);
    } catch (_) {
      /* 일부 브라우저는 사용자 입력 전 잠금을 허용하지 않습니다. */
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(_keepAwake(state == AppLifecycleState.resumed));
  }

  Future<void> fullscreen() async {
    unawaited(_keepAwake(true));
    try {
      await enterFullscreen();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('이 기기에서 전체 화면을 사용할 수 없어요.')),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_keepAwake(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<BoardRepository>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('메뉴판'),
        actions: [
          IconButton(
            tooltip: '전체 화면',
            onPressed: fullscreen,
            icon: const Icon(Icons.fullscreen),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.s24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: FutureBuilder<void>(
                future: restore,
                builder: (context, state) {
                  if (state.connectionState != ConnectionState.done) {
                    return const CircularProgressIndicator();
                  }
                  if (state.hasError) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('저장된 연결 정보를 읽을 수 없어요.'),
                        TextButton(
                          onPressed: () =>
                              setState(() => restore = repo.restore()),
                          child: const Text('다시 시도'),
                        ),
                      ],
                    );
                  }
                  if (repo.connection == BoardConnection.connected) {
                    return const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_outline, size: 48),
                        Text('부스에 연결됐어요', style: AppTypography.h2),
                      ],
                    );
                  }
                  return BoardConnectForm(
                    onConnect: (code) {
                      unawaited(_keepAwake(true));
                      return repo.connect(code);
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
