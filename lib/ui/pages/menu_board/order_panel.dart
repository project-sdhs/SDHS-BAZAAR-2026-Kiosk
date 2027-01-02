import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

class OrderPanel extends StatelessWidget {
  const OrderPanel({super.key, required this.value});
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('주문하기', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            Center(
              child: QrImageView(
                data: value,
                size: 216,
                padding: const EdgeInsets.all(24),
                backgroundColor: Colors.white,
                semanticsLabel: '이 부스의 주문 QR 코드',
              ),
            ),
            const SizedBox(height: 16),
            const Text('1. 휴대폰으로 주문 QR을 스캔해요.'),
            const SizedBox(height: 8),
            const Text('2. 주문할 메뉴와 수량을 선택해요.'),
            const SizedBox(height: 8),
            const Text('3. 크레딧으로 결제해요.'),
          ],
        ),
      ),
    );
  }
}
