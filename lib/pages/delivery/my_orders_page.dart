// pages/delivery/my_orders_page.dart (Updated with extras display)
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import '../../models/order_model.dart';
import '../../providers/delivery_providers.dart';
import '../../providers/tracking_provider.dart';
import '../../services/location/location_permission_handler.dart';
import '../../providers/feature_flags_provider.dart';
import '../../services/error_handler_service.dart';
import '../../pages/auth/token_expired_page.dart';
import 'driver_cancel_order_page.dart';
import 'driver_order_details_page.dart';
import 'driver_service_request_history_list.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/gift_delivery_info.dart';
import 'package:food_app/widgets/gift_delivery_banner.dart';

class MyOrdersPage extends ConsumerStatefulWidget {
  const MyOrdersPage({super.key});

  @override
  ConsumerState<MyOrdersPage> createState() => _MyOrdersPageState();
}

class _MyOrdersPageState extends ConsumerState<MyOrdersPage>
    with SingleTickerProviderStateMixin {
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  bool _hasHandledTokenNavigation = false;
  final Set<int> _updatingOrderIds = {};
  final _scrollController = ScrollController();
  ProviderSubscription<int>? _reloadTickSub;
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _scrollController.addListener(_onScroll);

    ref.listenManual<int>(myOrdersLoadRequestProvider, (previous, next) {
      if (previous != next && mounted) {
        _loadMyOrders(reset: true);
      }
    });

    _reloadTickSub = ref.listenManual<int>(myOrdersReloadTickProvider, (
      previous,
      next,
    ) {
      if (previous != next && mounted) {
        _loadMyOrders(reset: true);
      }
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _reloadTickSub?.close();
    _hasHandledTokenNavigation = false;
    _updatingOrderIds.clear();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) {
      _loadMyOrders(reset: false);
    }
  }

  void _navigateToTokenExpiredPage([String? customMessage]) {
    if (_hasHandledTokenNavigation || !mounted) return;

    _hasHandledTokenNavigation = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => TokenExpiredPage(
            message:
                customMessage ?? 'my_orders_page.session_expired_message'.tr(),
            allowGuestMode: false,
          ),
        ),
        (route) => false,
      );
    });
  }

  void _handleTokenError(dynamic error) {
    if (ErrorHandlerService.isTokenError(error)) {
      _navigateToTokenExpiredPage(
        'Your session has expired while loading orders.',
      );
    }
  }

  void _setOrdersAndSync(List<Order> orders) {
    final scopedOrders = _ordersForCurrentDriver(orders);
    ref.read(myOrdersProvider.notifier).state = scopedOrders;
    _syncTrackingForAcceptedOrders(scopedOrders);
  }

  List<Order> _ordersForCurrentDriver(List<Order> orders) {
    final currentDriverId = ref.read(currentDeliveryManIdProvider);
    if (currentDriverId == null || currentDriverId == 0) {
      return orders;
    }

    return orders.where((order) {
      final assignedDriverId = order.deliveryDriverId;
      return assignedDriverId == null || assignedDriverId == currentDriverId;
    }).toList();
  }

  List<Order> _mergeFetchedWithLocalAccepted(List<Order> fetchedOrders) {
    final localOrders = ref.read(myOrdersProvider);
    if (localOrders.isEmpty) return fetchedOrders;

    final mergedById = <int, Order>{
      for (final order in fetchedOrders) order.id: order,
    };

    final now = DateTime.now();
    for (final local in localOrders) {
      final orderTime =
          local.acceptedDate ??
          local.createdAt ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final isRecent = now.difference(orderTime).inMinutes <= 3;
      if (local.status == OrderStatus.accepted && isRecent) {
        mergedById.putIfAbsent(local.id, () => local);
      }
    }

    final merged = mergedById.values.toList()
      ..sort((a, b) {
        final aTime =
            a.acceptedDate ??
            a.createdAt ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bTime =
            b.acceptedDate ??
            b.createdAt ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });

    return merged;
  }

  Future<void> _loadMyOrders({bool reset = true}) async {
    if (reset) {
      if (_isLoading) return;
      setState(() {
        _isLoading = true;
        _page = 0;
        _hasMore = true;
      });
    } else {
      if (_isLoading || _isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    }

    final nextPage = reset ? 1 : _page + 1;

    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);

      final result = await deliveryRepo.getMyOrders(page: nextPage, perPage: 10);

      if (result['success'] == true) {
        final dynamic data = result['data'];
        List<Order> pageOrders = [];

        if (data is List<Order>) {
          pageOrders = data;
        } else if (data is List) {
          if (data.isNotEmpty) {
            if (data.first is Order) {
              pageOrders = data.cast<Order>().toList();
            } else if (data.first is Map<String, dynamic>) {
              pageOrders = data
                  .whereType<Map<String, dynamic>>()
                  .map((json) => Order.fromJson(json))
                  .toList();
            }
          }
        }

        final hasMore = result['has_more'] == true;
        if (reset) {
          _setOrdersAndSync(_mergeFetchedWithLocalAccepted(pageOrders));
        } else {
          final existing = ref.read(myOrdersProvider);
          final existingIds = existing.map((o) => o.id).toSet();
          final merged = [
            ...existing,
            ...pageOrders.where((o) => !existingIds.contains(o.id)),
          ];
          _setOrdersAndSync(merged);
        }

        if (mounted) {
          setState(() {
            _page = nextPage;
            _hasMore = hasMore;
          });
        }
      } else {
        final errorKey = ErrorMapper.extractMessageKey(result);
        MessageHandler.showMessage(
          context,
          errorKey ?? 'my_orders_page.failed_load_orders',
        );

        if (reset) _setOrdersAndSync([]);
      }
    } catch (e) {
      _handleTokenError(e);

      if (mounted && !ErrorHandlerService.isTokenError(e)) {
        if (e is DioException) {
          final errorKey = ErrorMapper.handleDioError(e);
          MessageHandler.showMessage(context, errorKey);
        } else {
          final errorKey = ErrorMapper.handleGenericError(e);
          MessageHandler.showMessage(context, errorKey);
        }
      }

      if (reset) _setOrdersAndSync([]);
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Color _getStatusColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return AppColors.primary;
      case OrderStatus.accepted:
        return Colors.blue;
      case OrderStatus.delivered:
        return Colors.green;
      case OrderStatus.cancelled:
        return Colors.red;
    }
  }

  String _getStatusText(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return 'my_orders_page.status_pending'.tr();
      case OrderStatus.accepted:
        return 'my_orders_page.status_accepted'.tr();
      case OrderStatus.delivered:
        return 'my_orders_page.status_delivered'.tr();
      case OrderStatus.cancelled:
        return 'my_orders_page.status_cancelled'.tr();
    }
  }

  IconData _getStatusIcon(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return Icons.pending;
      case OrderStatus.accepted:
        return Icons.check_circle;
      case OrderStatus.delivered:
        return Icons.verified;
      case OrderStatus.cancelled:
        return Icons.cancel;
    }
  }

  // ✅ Get unique businesses from order items
  List<String> _getUniqueBusinesses(Order order) {
    final businesses = <String>{};
    for (final item in order.itemsList) {
      if (item.businessName.isNotEmpty && item.businessName != 'unknown') {
        businesses.add(item.businessName);
      }
    }
    return businesses.toList();
  }

  // ✅ Get display text for businesses
  String _getBusinessesText(Order order) {
    final businesses = _getUniqueBusinesses(order);

    if (businesses.isEmpty) return 'my_orders_page.multiple_stores'.tr();
    if (businesses.length == 1) return businesses.first;

    return '${businesses.length} ${'my_orders_page.stores'.tr()}';
  }

  String _trSafe(String key, String fallback) {
    final value = key.tr();
    return value == key ? fallback : value;
  }

  String? _cleanText(String? value) {
    final cleaned = value?.trim();
    return cleaned == null || cleaned.isEmpty ? null : cleaned;
  }

  Widget _buildNotesPreview(Order order) {
    final orderNotes = _cleanText(order.notes);
    final locationNotes = _cleanText(order.locationNotes);
    final lines = <String>[
      if (orderNotes != null)
        '${_trSafe('available_orders_page.additional_notes', 'Additional Notes')}: $orderNotes',
      if (locationNotes != null)
        '${_trSafe('available_orders_page.location_notes', 'Location Notes')}: $locationNotes',
    ];

    if (lines.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.primaryDisabled.withOpacity(0.35),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.primaryDisabled),
        ),
        child: Text(
          lines.join('\n'),
          style: const TextStyle(fontSize: 11, color: Colors.black87),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  // ✅ NEW: Calculate total extras count for an order (top-level items only)
  int _getTotalExtrasCount(Order order) {
    int totalExtras = 0;
    for (final item in order.itemsList) {
      if (item.sourceType != 'pack_item') {
        totalExtras += item.extras?.length ?? 0;
      }
    }
    return totalExtras;
  }

  Future<void> _updateOrderStatus(Order order, OrderStatus newStatus) async {
    setState(() => _updatingOrderIds.add(order.id));

    // Stop tracking immediately when driver marks delivered to avoid any
    // extra updates while the API request is in-flight.
    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      final result = await deliveryRepo.updateOrderStatus(order.id, newStatus);

      // ✅ FIX: Check result['success'] instead of result
      if (result['success'] == true && mounted) {
        // Update local orders list
        final myOrders = ref.read(myOrdersProvider);
        final updatedOrders = myOrders.map((o) {
          if (o.id == order.id) {
            return o.copyWith(status: newStatus);
          }
          return o;
        }).toList();

        ref.read(myOrdersProvider.notifier).state = updatedOrders;

        // ✅ Use MessageHandler instead of ScaffoldMessenger
        //"تم تحديث الطلب #{id} إلى {status}
        MessageHandler.showMessage(
          context,
          'my_orders_page.success.order_marked',
          namedArgs: {
            'id': order.displayId.toString(),
            'status': _getStatusText(newStatus),
          },
        );

        if (newStatus == OrderStatus.delivered) {
          await ref
              .read(trackingControllerProvider.notifier)
              .removeTrackingForFinishedOrder(order.id);
        }
      } else {
        // ✅ Show error from backend
        final errorKey = ErrorMapper.extractMessageKey(result);
        if (_isStaleOrderResult(result)) {
          _removeStaleOrder(order.id);
          MessageHandler.showMessage(
            context,
            'available_orders_page.order_taken_by_driver_generic',
          );
        } else {
          MessageHandler.showMessage(
            context,
            errorKey ?? 'my_orders_page.failed_update_status',
          );
        }
      }
    } catch (e) {
      if (ErrorHandlerService.isTokenError(e)) {
        _navigateToTokenExpiredPage(
          'my_orders_page.session_expired_status_update',
        );
        return;
      }

      if (mounted) {
        // ✅ Handle other errors using ErrorMapper
        if (e is DioException) {
          final errorKey = ErrorMapper.handleDioError(e);
          if (_isStaleOrderResult({
            'error_key': errorKey,
            'status_code': e.response?.statusCode,
            'data': e.response?.data,
          })) {
            _removeStaleOrder(order.id);
            MessageHandler.showMessage(
              context,
              'available_orders_page.order_taken_by_driver_generic',
            );
          } else {
            MessageHandler.showMessage(context, errorKey);
          }
        } else {
          final errorKey = ErrorMapper.handleGenericError(e);
          MessageHandler.showMessage(context, errorKey);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _updatingOrderIds.remove(order.id));
      }
    }
  }

  bool _isStaleOrderResult(Map<String, dynamic> result) {
    final statusCode = result['status_code'] is int
        ? result['status_code'] as int
        : int.tryParse(result['status_code']?.toString() ?? '');
    if (statusCode == 404 || statusCode == 409) return true;

    final raw = [
      ErrorMapper.extractMessageKey(result),
      result['data']?.toString(),
    ].whereType<String>().join(' ').toLowerCase();

    return raw.contains('api.not_found') ||
        raw.contains('not_found') ||
        raw.contains('not available') ||
        raw.contains('not_available') ||
        raw.contains('no longer') ||
        raw.contains('another driver');
  }

  void _removeStaleOrder(int orderId) {
    ref
        .read(myOrdersProvider.notifier)
        .update(
          (orders) => orders
              .where(
                (order) => order.id != orderId && order.orderNumber != orderId,
              )
              .toList(),
        );
  }

  Future<void> _openDriverCancelPage(Order order) async {
    if (order.status != OrderStatus.accepted) {
      MessageHandler.showMessage(context, 'driver_cancel_page.only_accepted');
      return;
    }

    final cancelled = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => DriverCancelOrderPage(order: order)),
    );

    if (cancelled == true && mounted) {
      final myOrders = ref.read(myOrdersProvider);
      final updatedOrders = myOrders.map((o) {
        if (o.id == order.id) {
          return o.copyWith(status: OrderStatus.cancelled);
        }
        return o;
      }).toList();
      ref.read(myOrdersProvider.notifier).state = updatedOrders;

      await ref
          .read(trackingControllerProvider.notifier)
          .removeTrackingForFinishedOrder(order.id);
    }
  }

  void _syncTrackingForAcceptedOrders(List<Order> orders) {
    final flags = ref.read(featureFlagsProvider).valueOrNull;
    final trackingEnabled = flags?.showTrackOrder ?? true;
    final tracker = ref.read(trackingControllerProvider.notifier);

    final acceptedOrders =
        orders.where((o) => o.status == OrderStatus.accepted).toList()
          ..sort((a, b) {
            final aTime =
                a.acceptedDate ??
                a.createdAt ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final bTime =
                b.acceptedDate ??
                b.createdAt ??
                DateTime.fromMillisecondsSinceEpoch(0);
            return bTime.compareTo(aTime);
          });
    final int? activeAcceptedOrderId = acceptedOrders.isNotEmpty
        ? acceptedOrders.first.id
        : null;

    for (final o in orders) {
      if (trackingEnabled && o.status == OrderStatus.accepted) {
        if (o.id != activeAcceptedOrderId) {
          tracker.stopTrackingForOrder(o.id, clearRemote: true);
        }
      } else {
        unawaited(tracker.removeTrackingForFinishedOrder(o.id));
      }
    }
  }

  void _showOrderDetails(Order order) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => OrderDetailsPage(order: order)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myOrders = ref.watch(myOrdersProvider);

    return Column(
      children: [
        Material(
          color: Colors.white,
          child: TabBar(
            controller: _tabs,
            labelColor: AppColors.primary,
            unselectedLabelColor: Colors.grey,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(text: 'my_orders_page.tab_orders'.tr()),
              Tab(text: 'my_orders_page.tab_requests'.tr()),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _buildOrdersTab(myOrders),
              const DriverServiceRequestHistoryListPage(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOrdersTab(List<Order> myOrders) {
    if (_isLoading && myOrders.isEmpty) {
      return _buildLoadingState();
    }

    if (myOrders.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      onRefresh: () => _loadMyOrders(reset: true),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(16),
        itemCount: myOrders.length + (_isLoadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= myOrders.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final order = myOrders[index];
          return _buildOrderCard(order);
        },
      ),
    );
  }

  Widget _buildOrderCard(Order order) {
    final businesses = _getUniqueBusinesses(order);
    final totalExtrasCount = _getTotalExtrasCount(order);

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => _showOrderDetails(order),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Order Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Order ${order.displayId}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${'order_details_page.created'.tr()}: ${_formatOrderTime(order.createdAt)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                        if (order.acceptedDate != null)
                          Text(
                            '✓ ${'order_details_page.accepted_date'.tr()}: ${_formatOrderTime(order.acceptedDate)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.green,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _getStatusColor(order.status).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _getStatusColor(order.status),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(order.status),
                          size: 14,
                          color: _getStatusColor(order.status),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _getStatusText(order.status),
                          style: TextStyle(
                            color: _getStatusColor(order.status),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Customer Info
              Row(
                children: [
                  const Icon(Icons.person, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.customerName,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.phone, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    order.clientPhone,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
              Builder(
                builder: (_) {
                  final gift = GiftDeliveryInfo.fromPayload(
                    isGift: order.isGift,
                    recipientName: order.recipientName,
                    recipientPhone: order.recipientPhone,
                    locationNotes: order.locationNotes,
                    senderName: order.clientName,
                    recipientAddress: order.address,
                  );
                  if (!gift.isGift) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: GiftDeliveryBanner(
                      info: gift,
                      compact: true,
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),

              // ✅ FIXED: Store Information - Shows multiple businesses
              Row(
                children: [
                  // Store Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.store,
                              size: 14,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _getBusinessesText(order),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        // ✅ NEW: Show business badges for multiple stores
                        if (businesses.length > 1) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 4,
                            runSpacing: 2,
                            children: businesses.take(3).map((business) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.blue.shade100,
                                    width: 0.5,
                                  ),
                                ),
                                child: Text(
                                  business,
                                  style: const TextStyle(
                                    fontSize: 9,
                                    color: Colors.blue,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                          ),
                          if (businesses.length > 3)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '+ ${businesses.length - 3} more',
                                style: const TextStyle(
                                  fontSize: 9,
                                  color: Colors.grey,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),

                  // Delivery Address
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on,
                              size: 14,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Delivery',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          order.address,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (order.locationName != null ||
                            order.floor != null ||
                            order.buildingName != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (order.locationName != null)
                                order.locationName!,
                              if (order.buildingName != null)
                                'Bldg: ${order.buildingName!}',
                              if (order.floor != null) 'Fl: ${order.floor!}',
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.grey,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              _buildNotesPreview(order),
              const SizedBox(height: 12),

              // ✅ UPDATED: Order Items Preview with Extras
              _buildOrderItemsPreview(order),
              const SizedBox(height: 12),

              // Order Total and Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${order.totalPrice.toStringAsFixed(2)} MAD',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.primary,
                        ),
                      ),
                      // ✅ NEW: Show extras count if any
                      if (totalExtrasCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'my_orders_page.includes_extras'.tr(
                              namedArgs: {'count': totalExtrasCount.toString()},
                            ),
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.green,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                  _buildActionButton(order),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOrderItemsPreview(Order order) {
    // Use top-level count only (excludes pack_item children) so the "+N more"
    // text matches the item_count the API sends.
    final topLevelItems = order.itemsList
        .where((item) => item.sourceType != 'pack_item')
        .toList();
    final totalItems = topLevelItems.length;
    final previewItems = topLevelItems.take(2).toList();
    final totalExtrasCount = _getTotalExtrasCount(order);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...previewItems.map((item) {
          final hasExtras = item.extras != null && item.extras!.isNotEmpty;

          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Main Item
                Row(
                  children: [
                    Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(
                        color: Colors.grey,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.isVariablePrice
                                ? (item.budgetHint.isNotEmpty
                                    ? '${item.budgetHint} ${item.productName}'
                                    : item.productName)
                                : (item.quantityLabel.isNotEmpty
                                    ? '${item.quantityLabel} ${item.productName}'
                                    : item.productName),
                            style: const TextStyle(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          // ✅ NEW: Show business name for each item
                          if (item.businessName.isNotEmpty &&
                              item.businessName != 'unknown')
                            Text(
                              'From: ${item.businessName}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.grey,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${item.price.toStringAsFixed(2)} MAD',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        // ✅ NEW: Show extras indicator
                        if (hasExtras)
                          Text(
                            '+${item.extras!.length} extras',
                            style: const TextStyle(
                              fontSize: 9,
                              color: Colors.green,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),

                // ✅ NEW: Show extras preview for this item
                if (hasExtras) ...[
                  const SizedBox(height: 2),
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 2,
                      children: item.extras!.values.take(2).map((extra) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: Colors.green.shade100,
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 3,
                                height: 3,
                                decoration: const BoxDecoration(
                                  color: Colors.green,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '${extra.quantity}x ${extra.productName}',
                                style: const TextStyle(
                                  fontSize: 8,
                                  color: Colors.green,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  if (item.extras!.length > 2)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 2),
                      child: Text(
                        '+ ${item.extras!.length - 2} more extras',
                        style: const TextStyle(
                          fontSize: 8,
                          color: Colors.green,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          );
        }).toList(),

        if (totalItems > 2)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 4,
                  decoration: const BoxDecoration(
                    color: Colors.grey,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '+ ${totalItems - 2} more items',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.grey,
                    fontStyle: FontStyle.italic,
                  ),
                ),
                // ✅ NEW: Show total extras count
                if (totalExtrasCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      '• $totalExtrasCount extras total',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.green,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildActionButton(Order order) {
    final isUpdating = _updatingOrderIds.contains(order.id);

    if (isUpdating) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    switch (order.status) {
      case OrderStatus.accepted:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton(
              onPressed: () => _openDriverCancelPage(order),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red),
                foregroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'driver_cancel_page.cancel_button'.tr(),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () => _showMarkAsDeliveredConfirmation(order),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'my_orders_page.mark_delivered'.tr(),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        );

      default:
        return const SizedBox();
    }
  }

  Future<void> _showMarkAsDeliveredConfirmation(Order order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('my_orders_page.confirm_delivery'.tr()),
        content: Text(
          'my_orders_page.confirm_delivery_msg'.tr(
            namedArgs: {'id': order.displayId.toString()},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('common.cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: Text('my_orders_page.mark_delivered'.tr()),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _updateOrderStatus(order, OrderStatus.delivered);
    }
  }

  String _formatOrderTime(DateTime? orderTime) {
    if (orderTime == null) return 'my_orders_page.unknown_time'.tr();

    final now = DateTime.now();
    final difference = now.difference(orderTime);

    if (difference.inMinutes < 1) {
      return 'my_orders_page.just_now'.tr();
    } else if (difference.inMinutes < 60) {
      return 'my_orders_page.minutes_ago'.tr(
        namedArgs: {'count': difference.inMinutes.toString()},
      );
    } else if (difference.inHours < 24) {
      return 'my_orders_page.hours_ago'.tr(
        namedArgs: {'count': difference.inHours.toString()},
      );
    } else {
      return 'my_orders_page.days_ago'.tr(
        namedArgs: {'count': difference.inDays.toString()},
      );
    }
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text('my_orders_page.loading_orders'.tr()),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.delivery_dining_outlined,
                size: 50,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'my_orders_page.no_active_orders'.tr(),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'my_orders_page.no_active_orders_desc1'.tr(),
              style: const TextStyle(fontSize: 14, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'my_orders_page.no_active_orders_desc2'.tr(),
              style: const TextStyle(fontSize: 12, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _isLoading ? null : () => _loadMyOrders(reset: true),
              icon: _isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh, size: 18),
              label: Text(
                _isLoading
                    ? 'my_orders_page.loading_dot'.tr()
                    : 'my_orders_page.refresh_orders'.tr(),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
