import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';

class BoothHeader extends StatelessWidget {
  const BoothHeader({
    super.key,
    required this.booth,
    required this.orderingPaused,
  });
  final Map<String, dynamic> booth;
  final bool orderingPaused;

  @override
  Widget build(BuildContext context) {
    final open = booth['status'] == 'open';
    final status = switch (booth['status']) {
      'open' => '운영 중',
      'preparing' => '준비 중',
      'closed' => '영업 마감',
      _ => '운영 상태 확인 중',
    };
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.s8,
            runSpacing: AppSpacing.s4,
            children: [
              Semantics(
                liveRegion: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: open ? AppColors.weakBackground : AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.r8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s8,
                      vertical: AppSpacing.s4,
                    ),
                    child: Text(
                      status,
                      style: AppTypography.body.copyWith(
                        color: open ? AppColors.weakForeground : AppColors.body,
                      ),
                    ),
                  ),
                ),
              ),
              if (open && orderingPaused) const Chip(label: Text('주문 일시 정지')),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          Semantics(
            header: true,
            child: Text(booth['name'] as String, style: AppTypography.h1),
          ),
          const SizedBox(height: AppSpacing.s8),
          Wrap(
            spacing: AppSpacing.s16,
            runSpacing: AppSpacing.s8,
            children: [
              if (booth['class'] case {'name': final String name}
                  when name.isNotEmpty)
                Text(name),
              if (booth['location'] case {'label': final String location}
                  when location.isNotEmpty)
                Text(location),
              if (booth['closeTime'] case final String time
                  when time.isNotEmpty)
                Text('$time 마감'),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),
          const Divider(height: 1),
        ],
      ),
    );
  }
}
