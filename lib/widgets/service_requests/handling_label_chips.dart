import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/theme/app_colors.dart';

class HandlingLabelChips extends StatelessWidget {
  const HandlingLabelChips({
    super.key,
    required this.labels,
  });

  final List<ServiceRequestHandlingLabel> labels;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    final language = context.locale.languageCode;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final label in labels)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4EC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFFD4B8)),
            ),
            child: Text(
              label.localizedTitle(language),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
      ],
    );
  }
}
