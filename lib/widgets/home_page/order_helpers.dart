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
      return orderTr('order_status.pending', 'قيد الانتظار').toUpperCase();
    case OrderStatus.accepted:
      return orderTr('order_status.accepted', 'مقبول').toUpperCase();
    case OrderStatus.delivered:
      return orderTr('order_status.delivered', 'تم التوصيل').toUpperCase();
    case OrderStatus.cancelled:
      return orderTr('order_status.cancelled', 'ملغي').toUpperCase();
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
