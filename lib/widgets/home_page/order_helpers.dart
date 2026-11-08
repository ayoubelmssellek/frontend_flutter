import 'package:flutter/material.dart';
import 'package:food_app/models/client_order_model.dart';
import 'order_theme.dart';
import 'package:food_app/theme/app_colors.dart';

/// Get status-specific icon
IconData getOrderStatusIcon(OrderStatus status) {
  switch (status) {
    case OrderStatus.pending:
      return Icons.access_time_rounded;
    case OrderStatus.accepted:
      return Icons.check_circle_rounded;
    case OrderStatus.delivered:
      return Icons.local_shipping_rounded;
    case OrderStatus.cancelled:
      return Icons.cancel_rounded;
  }
}

/// Get status-specific color
Color getOrderStatusColor(OrderStatus status) {
  switch (status) {
    case OrderStatus.pending:
      return AppColors.primary;
    case OrderStatus.accepted:
      return Colors.green;
    case OrderStatus.delivered:
      return secondaryRed;
    case OrderStatus.cancelled:
      return greyText;
  }
}

/// Get status-specific text
String getOrderStatusText(OrderStatus status) {
  switch (status) {
    case OrderStatus.pending:
      return orderTr('order_status.pending', 'Pending');
    case OrderStatus.accepted:
      return orderTr('order_status.accepted', 'Accepted');
    case OrderStatus.delivered:
      return orderTr('order_status.delivered', 'Delivered');
    case OrderStatus.cancelled:
      return orderTr('order_status.cancelled', 'Cancelled');
  }
}

/// Progress step for active-order cards — matches real order statuses.
/// 0 = pending, 1 = accepted, 2 = delivered (complete), -1 = cancelled.
int getActiveOrderStep(ClientOrder order) {
  switch (order.status) {
    case OrderStatus.pending:
      return 0;
    case OrderStatus.accepted:
      return 1;
    case OrderStatus.delivered:
      return 2;
    case OrderStatus.cancelled:
      return -1;
  }
}

/// Short human headline for the active card (most important line).
String getActiveOrderHeadline(ClientOrder order) {
  switch (order.status) {
    case OrderStatus.pending:
      return orderTr(
        'order.active_card.waiting_confirm',
        'Waiting for confirmation',
      );
    case OrderStatus.accepted:
      if (order.enableDriverTracking || order.deliveryDriver != null) {
        return orderTr('order.active_card.on_the_way', 'On the way');
      }
      return orderTr('order.active_card.accepted', 'Accepted');
    case OrderStatus.delivered:
      return orderTr('order.active_card.delivered', 'Delivered');
    case OrderStatus.cancelled:
      return orderTr('order.active_card.cancelled', 'Cancelled');
  }
}

String getActiveOrderStepLabel(int step) {
  switch (step) {
    case 0:
      return orderTr('order.active_card.step_pending', 'Pending');
    case 1:
      return orderTr('order.active_card.step_accepted', 'Accepted');
    case 2:
      return orderTr('order.active_card.step_delivered', 'Delivered');
    default:
      return '';
  }
}

/// Format date/time to readable format (DD/MM/YYYY • HH:MM)
String formatOrderDateTime(DateTime dateTime) {
  final day = dateTime.day.toString().padLeft(2, '0');
  final month = dateTime.month.toString().padLeft(2, '0');
  final year = dateTime.year;
  final hour = dateTime.hour.toString().padLeft(2, '0');
  final minute = dateTime.minute.toString().padLeft(2, '0');

  return '$day/$month/$year • $hour:$minute';
}

/// Get unique store names from order
List<String> getUniqueStores(ClientOrder order) {
  if (order.storeNames.isNotEmpty) {
    return List<String>.from(order.storeNames);
  }

  final storeNames = <String>{};

  // Add the main business name
  if (order.restaurantName != null &&
      order.restaurantName!.trim().isNotEmpty &&
      !isUnknownStoreName(order.restaurantName!)) {
    storeNames.add(order.restaurantName!);
  }

  // Add all business names from items
  for (final item in order.items.values) {
    if (item.sourceType != 'pack_item' &&
        item.businessName.trim().isNotEmpty &&
        !isUnknownStoreName(item.businessName)) {
      storeNames.add(item.businessName);
    }
  }

  return storeNames.toList();
}

bool isUnknownStoreName(String value) {
  final normalized = value.trim().toLowerCase();
  return normalized == 'unknown store' ||
      normalized == 'unknown' ||
      normalized == 'n/a';
}
