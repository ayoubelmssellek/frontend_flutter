import 'package:flutter/material.dart';
import 'package:food_app/config/feature_flags_defaults.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/services/feature_flags_service.dart';
import 'package:food_app/theme/app_colors.dart';
import 'order_theme.dart';
import 'order_helpers.dart';

/// Home active-order card — id, status, track/view only.
class OrderCard extends StatelessWidget {
  final ClientOrder order;
  final VoidCallback onTap;

  const OrderCard({super.key, required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final statusColor = getOrderStatusColor(order.status);
    final step = getActiveOrderStep(order);
    final headline = getActiveOrderHeadline(order);
    final isCancelled = order.status == OrderStatus.cancelled;
    return ListenableBuilder(
      listenable: FeatureFlagsService.instance,
      builder: (context, _) {
        final showTrack = order.status == OrderStatus.accepted &&
            order.enableDriverTracking &&
            FeatureFlagsService.instance.isOn(FeatureFlagKeys.clientTrackDriver);

        return _OrderCardBody(
          order: order,
          onTap: onTap,
          showTrack: showTrack,
          statusColor: statusColor,
          step: step,
          headline: headline,
          isCancelled: isCancelled,
        );
      },
    );
  }
}

class _OrderCardBody extends StatelessWidget {
  const _OrderCardBody({
    required this.order,
    required this.onTap,
    required this.showTrack,
    required this.statusColor,
    required this.step,
    required this.headline,
    required this.isCancelled,
  });

  final ClientOrder order;
  final VoidCallback onTap;
  final bool showTrack;
  final Color statusColor;
  final int step;
  final String headline;
  final bool isCancelled;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: black.withValues(alpha: 0.07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        getOrderStatusIcon(order.status),
                        size: 22,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            headline,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                              color: statusColor,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            orderTr(
                              'order.active_card.order_number',
                              'Order #{id}',
                            ).replaceAll('{id}', '${order.displayOrderId}'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                if (!isCancelled) ...[
                  const SizedBox(height: 14),
                  _OrderStatusStepper(
                    activeStep: step.clamp(0, 2),
                    completed: order.status == OrderStatus.delivered,
                    accent: statusColor,
                  ),
                ],

                const Spacer(),

                SizedBox(
                  width: double.infinity,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      showTrack
                          ? orderTr(
                              'order.active_card.track_driver',
                              'Track Driver',
                            )
                          : orderTr(
                              'order.active_card.see_details',
                              'See details',
                            ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrderStatusStepper extends StatelessWidget {
  const _OrderStatusStepper({
    required this.activeStep,
    required this.completed,
    required this.accent,
  });

  final int activeStep;
  final bool completed;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    const stepCount = 3;
    return Column(
      children: [
        SizedBox(
          height: 14,
          child: Row(
            children: [
              for (var i = 0; i < stepCount; i++) ...[
                if (i > 0)
                  Expanded(
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: (completed || i <= activeStep)
                            ? accent
                            : lightGrey,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                _StepDot(
                  filled: completed || i <= activeStep,
                  current: !completed && i == activeStep,
                  color: accent,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < stepCount; i++)
              Expanded(
                child: Text(
                  getActiveOrderStepLabel(i),
                  textAlign: i == 0
                      ? TextAlign.start
                      : (i == stepCount - 1
                          ? TextAlign.end
                          : TextAlign.center),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: (completed || i == activeStep)
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: (completed || i <= activeStep)
                        ? AppColors.ink
                        : AppColors.mutedSoft,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.filled,
    required this.current,
    required this.color,
  });

  final bool filled;
  final bool current;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: current ? 12 : 9,
      height: current ? 12 : 9,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? color : Colors.white,
        border: Border.all(
          color: filled ? color : lightGrey,
          width: current ? 2.5 : 1.5,
        ),
        boxShadow: current
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
    );
  }
}
