import 'package:flutter/material.dart';

import '../../../data/api/api_client.dart';

class MenuGrid extends StatelessWidget {
  const MenuGrid({super.key, required this.snapshot});
  final Map<String, dynamic> snapshot;

  @override
  Widget build(BuildContext context) {
    final menus = (snapshot['menus'] as List? ?? [])
        .whereType<Map<String, dynamic>>();
    final popular = (snapshot['popularMenuIds'] as List? ?? []).toSet();
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('메뉴', style: Theme.of(context).textTheme.headlineSmall),
          const Text('가격은 크레딧 단위예요.'),
          const SizedBox(height: 16),
          if (menus.isEmpty) const Text('등록된 메뉴가 없어요.'),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = ((constraints.maxWidth + 16) / 232).floor().clamp(
                1,
                5,
              );
              final width =
                  (constraints.maxWidth - 16 * (columns - 1)) / columns;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final menu in menus)
                    SizedBox(
                      width: width,
                      child: _MenuCard(
                        key: ValueKey(menu['id']),
                        menu: menu,
                        popular: popular.contains(menu['id']),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({super.key, required this.menu, required this.popular});
  final Map<String, dynamic> menu;
  final bool popular;

  @override
  Widget build(BuildContext context) {
    final description = menu['description'] as String?;
    final image = menu['imageUrl'] as String?;
    final price = menu['price'].toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.restaurant_menu)),
    );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: image == null || image.isEmpty
                ? placeholder
                : Image.network(
                    Uri.parse(ApiClient.defaultBaseUrl)
                        .resolve(image)
                        .toString(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => placeholder,
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (menu['onSale'] == false || popular)
                  Wrap(
                    spacing: 8,
                    children: [
                      if (menu['onSale'] == false)
                        const Chip(label: Text('품절')),
                      if (popular) const Chip(label: Text('인기')),
                    ],
                  ),
                Text(
                  menu['name'] as String,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (description != null && description.isNotEmpty)
                  Text(description),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(price, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(width: 4),
                    Image.asset(
                      'assets/images/credit_coin.png',
                      width: 24,
                      height: 24,
                      semanticLabel: '크레딧',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
