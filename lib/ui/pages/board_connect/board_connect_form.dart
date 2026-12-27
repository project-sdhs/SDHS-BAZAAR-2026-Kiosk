import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../data/api/api_client.dart';

class BoardConnectForm extends StatefulWidget {
  const BoardConnectForm({super.key, required this.onConnect});
  final Future<int> Function(String) onConnect;
  @override
  State<BoardConnectForm> createState() => _BoardConnectFormState();
}

class _BoardConnectFormState extends State<BoardConnectForm> {
  final controller = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void edit(String value) {
    setState(() {
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
      error = null;
    });
  }

  Future<void> submit() async {
    if (busy || controller.text.length != 6) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onConnect(controller.text);
    } catch (e) {
      if (!mounted) return;
      setState(
        () => error = switch (e) {
          ApiException(statusCode: 400) => '숫자 6자리 부스 코드를 입력해 주세요.',
          ApiException(statusCode: 404) => '부스를 찾을 수 없어요. 코드를 확인해 주세요.',
          ApiException(statusCode: 429) => '연결 요청이 많아요. 잠시 후 다시 시도해 주세요.',
          _ => '연결하지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.',
        },
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget number(String digit) => Expanded(
    child: OutlinedButton(
      onPressed: busy || controller.text.length >= 6
          ? null
          : () => edit(controller.text + digit),
      child: Text(digit),
    ),
  );
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('부스 연결', style: AppTypography.h1),
      const Text('부스 코드 6자리를 입력하세요.'),
      const SizedBox(height: AppSpacing.s16),
      TextField(
        controller: controller,
        enabled: !busy,
        keyboardType: TextInputType.none,
        textAlign: TextAlign.center,
        style: AppTypography.h2,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        onChanged: (_) => setState(() => error = null),
        onSubmitted: (_) => submit(),
        decoration: const InputDecoration(
          labelText: '부스 코드',
          border: OutlineInputBorder(),
        ),
      ),
      if (error != null)
        Semantics(
          liveRegion: true,
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      const SizedBox(height: AppSpacing.s16),
      for (final digits in ['123', '456', '789'])
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s8),
          child: Row(
            spacing: AppSpacing.s8,
            children: [for (final digit in digits.split('')) number(digit)],
          ),
        ),
      Row(
        spacing: AppSpacing.s8,
        children: [
          Expanded(
            child: TextButton(
              onPressed: busy || controller.text.isEmpty
                  ? null
                  : () => edit(''),
              child: const Text('전체 지우기'),
            ),
          ),
          number('0'),
          Expanded(
            child: IconButton(
              tooltip: '한 자리 지우기',
              onPressed: busy || controller.text.isEmpty
                  ? null
                  : () => edit(
                      controller.text.substring(0, controller.text.length - 1),
                    ),
              icon: const Icon(Icons.backspace_outlined),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
      FilledButton(
        onPressed: busy || controller.text.length != 6 ? null : submit,
        child: Text(busy ? '연결 중…' : '연결하기'),
      ),
    ],
  );
}
