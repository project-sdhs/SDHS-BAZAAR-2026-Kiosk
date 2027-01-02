import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/kiosk_fullscreen.dart';
import '../../../data/repositories/board_repository.dart';
import '../../../state/board_feed.dart';
import '../../components/empty_state_view.dart';
import '../board_connect/board_connect_form.dart';
import 'booth_header.dart';
import 'menu_grid.dart';
import 'order_panel.dart';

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
    final retrying = context.select<BoardFeed?, bool>(
      (feed) => feed?.status == BoardFeedStatus.retrying,
    );
    final snapshot = context.select<BoardFeed?, Map<String, dynamic>?>(
      (feed) => feed?.snapshot,
    );
    final booth = snapshot?['booth'];
    final showHeader =
        repo.connection == BoardConnection.connected &&
        !retrying &&
        booth is Map<String, dynamic> &&
        booth['name'] is String;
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
      body: showHeader
          ? SafeArea(
              child: ListView(
                children: [
                  BoothHeader(
                    booth: booth,
                    orderingPaused: snapshot?['orderingPaused'] == true,
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final grid = MenuGrid(snapshot: snapshot!);
                      final value = snapshot['orderQrValue'];
                      if (booth['status'] != 'open' ||
                          snapshot['orderingPaused'] == true ||
                          value is! String ||
                          value.trim().isEmpty)
                        return grid;
                      final panel = OrderPanel(value: value);
                      if (constraints.maxWidth < 760) {
                        return Column(children: [panel, grid]);
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: grid),
                          SizedBox(
                            width: (constraints.maxWidth * 0.3125)
                                .clamp(280.0, 400.0)
                                .toDouble(),
                            child: panel,
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            )
          : SafeArea(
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
                        if (repo.connection == BoardConnection.replaced) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(
                                liveRegion: true,
                                child: const EmptyStateView(
                                  icon: Icons.devices_outlined,
                                  title: '다른 기기가 연결됐어요',
                                  description: '이 부스의 메뉴판이 다른 기기로 옮겨졌어요. 이 기기를 다시 사용하려면 부스 코드를 입력해 주세요.',
                                ),
                              ),
                              const SizedBox(height: AppSpacing.s16),
                              FilledButton(
                                onPressed: repo.acknowledgeReplacement,
                                child: const Text('부스 코드 입력'),
                              ),
                            ],
                          );
                        }
                        if (repo.connection == BoardConnection.connected &&
                            retrying) {
                          return Semantics(
                            liveRegion: true,
                            child: const EmptyStateView(
                              icon: Icons.wifi_off_rounded,
                              title: '메뉴판 연결이 끊겼어요',
                              description: '다시 연결하는 중이에요. 네트워크 연결을 확인해 주세요. 연결되면 메뉴판이 자동으로 돌아와요.',
                            ),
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
