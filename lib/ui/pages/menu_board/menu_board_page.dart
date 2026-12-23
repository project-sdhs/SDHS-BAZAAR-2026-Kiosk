import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../data/api/api_client.dart';
import '../../../data/repositories/board_repository.dart';

class MenuBoardPage extends StatefulWidget {
  const MenuBoardPage({super.key});
  @override
  State<MenuBoardPage> createState() => _MenuBoardPageState();
}

class _MenuBoardPageState extends State<MenuBoardPage> {
  static const storage = FlutterSecureStorage();
  static const key = 'board_device_token';
  final code = TextEditingController();
  final stop = Completer<void>();
  bool busy = true;
  String? message;
  String? token;
  BoardJson? board;

  @override
  void initState() {
    super.initState();
    unawaited(restore());
  }

  Future<void> restore() async {
    String? saved;
    try {
      saved = await storage.read(key: key);
    } catch (_) {
      /* 기기 저장소가 없으면 코드로 연결합니다. */
    }
    if (!mounted) return;
    setState(() {
      token = saved;
      busy = false;
    });
    if (saved != null) await watch(saved);
  }

  Future<void> connect() async {
    if (busy) return;
    if (!RegExp(r'^\d{6}$').hasMatch(code.text)) {
      setState(() => message = '숫자 6자리 부스 코드를 입력해 주세요.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final next = await BoardRepository(context.read<ApiClient>())
          .connect(code.text);
      try {
        await storage.write(key: key, value: next);
      } catch (_) {
        /* 현재 세션에서는 계속 사용합니다. */
      }
      if (!mounted) return;
      setState(() {
        token = next;
        busy = false;
      });
      await watch(next);
    } catch (error) {
      if (mounted) {
        setState(() {
          busy = false;
          message = error is ApiException
              ? error.message
              : '서버에 연결하지 못했어요. 다시 시도해 주세요.';
        });
      }
    }
  }

  Future<void> watch(String current) async {
    final repo = BoardRepository(context.read<ApiClient>());
    Future<void> refresh() async {
      final data = await repo.snapshot(current);
      if (mounted) {
        setState(() {
          board = data;
          message = null;
        });
      }
    }

    while (mounted && token == current) {
      try {
        await refresh();
        if (!mounted) return;
        await for (final _ in repo.changes(current, stop.future)) {
          if (!mounted) return;
          await refresh();
        }
      } catch (error) {
        if (!mounted) return;
        if (error is ApiException && error.statusCode == 401) {
          try {
            await storage.delete(key: key);
          } catch (_) {}
          if (mounted) {
            setState(() {
              board = null;
              token = null;
              code.clear();
              message = error.code == 'BOARD_REPLACED'
                  ? '다른 기기가 연결됐어요. 다시 연결하려면 부스 코드를 입력해 주세요.'
                  : '연결이 만료됐어요. 부스 코드를 다시 입력해 주세요.';
            });
          }
          return;
        }
      }
      if (!mounted) return;
      setState(() => message = '서버에 다시 연결하고 있어요.');
      await Future.any([
        Future<void>.delayed(const Duration(seconds: 3)),
        stop.future,
      ]);
    }
  }

  @override
  void dispose() {
    stop.complete();
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = board;
    if (data == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.s24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '메뉴판',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: AppSpacing.s16),
                    if (token == null) ...[
                      TextField(
                        controller: code,
                        enabled: !busy,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        maxLength: 6,
                        decoration: const InputDecoration(
                          labelText: '부스 코드',
                          hintText: '숫자 6자리',
                        ),
                        onSubmitted: (_) => connect(),
                      ),
                      FilledButton(
                        onPressed: busy ? null : connect,
                        child: const Text('메뉴판 연결'),
                      ),
                    ] else
                      const CircularProgressIndicator(),
                    if (message != null) Text(message!),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final booth = data['booth'] as BoardJson;
    final menus = (data['menus'] as List).whereType<BoardJson>();
    final open = booth['status'] == 'open' && data['orderingPaused'] != true;
    final qr = data['orderQrValue'];
    return Scaffold(
      appBar: AppBar(title: Text('${booth['name']}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.s24),
          children: [
            Text(
              open
                  ? '주문 가능'
                  : data['orderingPaused'] == true
                  ? '주문 일시 정지'
                  : '주문 시간 외',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (message != null) Text(message!),
            if (menus.isEmpty) const Text('등록된 메뉴가 없어요.'),
            for (final menu in menus)
              ListTile(
                title: Text('${menu['name']}'),
                subtitle: menu['description'] is String
                    ? Text(menu['description'] as String)
                    : null,
                trailing: Text(
                  menu['onSale'] == true ? '${menu['price']}원' : '품절',
                ),
              ),
            if (open && message == null && qr is String && qr.isNotEmpty)
              Center(
                child: Column(
                  children: [
                    QrImageView(
                      data: qr,
                      size: 180,
                      semanticsLabel: '주문 QR 코드',
                    ),
                    const Text('주문하려면 QR 코드를 스캔하세요.'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
