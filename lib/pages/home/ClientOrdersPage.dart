import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/core/image_helper.dart'; // ADDED: Import ImageHelper
import 'package:food_app/widgets/home_page/client_order_details_page.dart';
import 'package:food_app/widgets/home_page/order_helpers.dart' as order_home;
import 'package:food_app/theme/app_colors.dart';

class ClientOrdersPage extends ConsumerStatefulWidget {
  const ClientOrdersPage({super.key});

  @override
  ConsumerState<ClientOrdersPage> createState() => _ClientOrdersPageState();
}

String _tr(String key, String fallback) {
  try {
    final dynamic translated = key.tr();
    if (translated is String && translated.isNotEmpty && translated != key) {
      return translated;
    }
    return fallback;
  } catch (e) {
    return fallback;
  }
}

class _ClientOrdersPageState extends ConsumerState<ClientOrdersPage> {
  OrderStatus? _selectedFilter;
  bool _isLoading = false;
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadOrders();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels < pos.maxScrollExtent - 240) return;

    final clientId = ref.read(clientIdProvider);
    if (clientId != 0) {
      ref.read(clientOrdersProvider.notifier).loadMore(clientId);
    }
  }

  Future<void> _loadOrders() async {
    if (_isLoading) return;

    setState(() => _isLoading = true);
    try {
      final isLoggedIn = ref.read(authStateProvider);
      if (!isLoggedIn) {
        return;
      }

      final clientId = ref.read(clientIdProvider);
      if (clientId != 0) {
        await ref
            .read(clientOrdersProvider.notifier)
            .loadClientOrders(clientId);
      }
    } catch (e) {
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _refreshOrders() async {
    try {
      final clientId = ref.read(clientIdProvider);
      if (clientId != 0) {
        await ref
            .read(clientOrdersProvider.notifier)
            .refreshClientOrders(clientId);
      }
    } catch (e) {
      // Silent fail - no error shown
    }
  }

  List<ClientOrder> _filterOrders(List<ClientOrder> orders) {
    if (_selectedFilter == null) return orders;
    return orders.where((order) => order.status == _selectedFilter).toList();
  }

  // Helper method to get unique store names from order
  List<String> _getUniqueStores(ClientOrder order) {
    return order_home.getUniqueStores(order);
  }

  String _getPrimaryStoreLogo(ClientOrder order) {
    for (final item in order.itemsList) {
      final raw = item.businessLogo.trim();
      if (raw.isNotEmpty) {
        return raw;
      }
    }
    return '';
  }

  String _getStoreLogoByName(ClientOrder order, String storeName) {
    final target = storeName.trim().toLowerCase();
    for (final item in order.itemsList) {
      if (item.businessName.trim().toLowerCase() == target) {
        final raw = item.businessLogo.trim();
        if (raw.isNotEmpty) {
          return raw;
        }
      }
    }
    return _getPrimaryStoreLogo(order);
  }

  String _resolveImageUrl(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) {
      return '';
    }

    final normalized = rawPath.replaceAll('\\/', '/').trim();
    final fullUrl = ImageHelper.getImageUrl(normalized);
    return Uri.encodeFull(fullUrl);
  }

  String _getOrderCountText(List<ClientOrder> orders) {
    if (_selectedFilter == null) {
      return '${orders.length} ${_tr('orders_page.total_orders', 'Total Orders')}';
    }

    final count = orders
        .where((order) => order.status == _selectedFilter)
        .length;
    final statusText = _getStatusText(_selectedFilter!);
    return '$count $statusText ${_tr('orders_page.orders', 'Orders')}';
  }

  List<ClientOrderItem> _getPurchasedLineItems(ClientOrder order) {
    final items = order.items.values.toList();
    // Count purchased lines only: regular products + pack parent rows.
    // Do not count included pack child rows.
    final purchasedLines = items
        .where((item) => item.sourceType != 'pack_item')
        .toList();

    return purchasedLines.isNotEmpty ? purchasedLines : items;
  }

  @override
  Widget build(BuildContext context) {
    final clientOrdersAsync = ref.watch(clientOrdersProvider);

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        title: Text(
          _tr('orders_page.title', 'My Orders'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: Colors.black,
            letterSpacing: -0.5,
          ),
        ),
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryYellow, accentYellow],
            ),
          ),
        ),
        foregroundColor: Colors.black,
        toolbarHeight: kToolbarHeight + 15, // Add 15px height
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
        ),
      ),
      body: Column(
        children: [
          // Filter Section
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                // Order Count
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: clientOrdersAsync.when(
                    data: (state) {
                      final filteredOrders = _filterOrders(state.orders);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.primary.withOpacity(0.2),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.shopping_bag_rounded,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _getOrderCountText(filteredOrders),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                    loading: () => Container(
                      width: 200,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    error: (error, stack) => const SizedBox(),
                  ),
                ),
                // Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildModernFilterChip(
                        null,
                        _tr('orders_page.all', 'All'),
                      ),
                      const SizedBox(width: 8),
                      _buildModernFilterChip(
                        OrderStatus.pending,
                        _tr('order_status.pending', 'Pending'),
                      ),
                      const SizedBox(width: 8),
                      _buildModernFilterChip(
                        OrderStatus.accepted,
                        _tr('order_status.accepted', 'Accepted'),
                      ),
                      const SizedBox(width: 8),
                      _buildModernFilterChip(
                        OrderStatus.delivered,
                        _tr('order_status.delivered', 'Delivered'),
                      ),
                      const SizedBox(width: 8),
                      _buildModernFilterChip(
                        OrderStatus.cancelled,
                        _tr('order_status.cancelled', 'Cancelled'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: clientOrdersAsync.when(
              loading: () => _buildLoadingState(),
              error: (error, stack) => _buildEmptyState(),
              data: (state) {
                final filteredOrders = _filterOrders(state.orders);

                if (filteredOrders.isEmpty) {
                  return _buildEmptyState();
                }

                final showLoader = state.isLoadingMore && _selectedFilter == null;

                return RefreshIndicator(
                  onRefresh: _refreshOrders,
                  backgroundColor: Colors.white,
                  color: AppColors.primary,
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: filteredOrders.length + (showLoader ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= filteredOrders.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      final order = filteredOrders[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _buildModernOrderCard(order),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernFilterChip(OrderStatus? status, String label) {
    final isSelected = _selectedFilter == status;
    return Container(
      decoration: BoxDecoration(
        gradient: isSelected
            ? _getStatusGradient(status ?? OrderStatus.pending)
            : null,
        color: isSelected ? null : Colors.white,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(
          color: isSelected ? Colors.transparent : const Color(0xFFE0E0E0),
          width: 1,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: _getStatusColor(
                    status ?? OrderStatus.pending,
                  ).withOpacity(0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(25),
        child: InkWell(
          onTap: () {
            setState(() {
              _selectedFilter = isSelected ? null : status;
            });
          },
          borderRadius: BorderRadius.circular(25),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (status != null)
                  Icon(
                    _getStatusIcon(status),
                    size: 14,
                    color: isSelected ? Colors.white : _getStatusColor(status),
                  ),
                if (status != null) const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? Colors.white : const Color(0xFF666666),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernOrderCard(ClientOrder order) {
    final purchasedItems = _getPurchasedLineItems(order);
    final itemCount = order.itemCount > 0 ? order.itemCount : purchasedItems.length;
    final firstItem = purchasedItems.isNotEmpty ? purchasedItems.first : null;
    final uniqueStores = _getUniqueStores(order);
    final hasMultipleStores = uniqueStores.length > 1;
    final primaryStoreName = uniqueStores.isNotEmpty
        ? uniqueStores.first
        : (order.restaurantName?.trim().isNotEmpty == true
              ? order.restaurantName!.trim()
              : _tr('order.store', 'Store'));
    final primaryStoreLogoUrl = _resolveImageUrl(
      _getStoreLogoByName(order, primaryStoreName),
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
            spreadRadius: 0,
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () {
            _showModernOrderDetails(order);
          },
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF0F0F0), width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      AppColors.primary.withOpacity(0.1),
                                      const Color(0xFFFF8E53).withOpacity(0.05),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '#${order.displayOrderId}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _formatOrderTime(order.createdAt),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF757575),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        gradient: _getStatusGradient(order.status),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: _getStatusColor(
                              order.status,
                            ).withOpacity(0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _getStatusIcon(order.status),
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _getStatusText(order.status),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Business/Store Info
                if (uniqueStores.isNotEmpty ||
                    (order.restaurantName?.trim().isNotEmpty ?? false))
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.store_rounded,
                            size: 16,
                            color: Color(0xFF757575),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  primaryStoreName,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1A1A1A),
                                  ),
                                  softWrap: true,
                                ),
                                // Show multiple stores indicator if applicable
                                if (hasMultipleStores)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.storefront_rounded,
                                          size: 10,
                                          color: AppColors.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '+ ${uniqueStores.length - 1} ${_tr('order.more_stores', 'more stores')}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                const SizedBox(height: 12),

                // ✅ ADDED: Additional Notes preview in order card (if available)
                if (order.hasNotes) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.note_rounded,
                        size: 14,
                        color: AppColors.primaryActive,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryDisabled.withOpacity(0.35),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            order.notes!,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.primaryActive,
                              fontStyle: FontStyle.italic,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                // Address
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      size: 14,
                      color: const Color(0xFF757575).withOpacity(0.8),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        order.address,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF666666),
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Items Summary
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F8F8),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$itemCount ${itemCount > 1 ? _tr('order.items', 'Items') : _tr('common.items', 'Item')}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF333333),
                            ),
                          ),
                          const SizedBox(width: 8), // ✅ Add spacing
                          if (firstItem != null)
                            Flexible(
                              // ✅ Wrap with Flexible
                              child: Text(
                                firstItem.productName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right, // ✅ Align to right
                              ),
                            ),
                        ],
                      ),
                      if (itemCount > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '+ ${itemCount - 1} ${_tr('order.more_items', 'more items')}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF757575),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Delivery Driver Info
                if (order.deliveryDriver != null)
                  Column(
                    children: [
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.blue.shade100),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: Colors.blue.shade100,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.delivery_dining_rounded,
                                size: 16,
                                color: Colors.blue.shade800,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _tr(
                                      'order.delivery_driver',
                                      'Delivery Driver',
                                    ),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.blue.shade700,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    order.deliveryDriver!.name,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF333333),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                const SizedBox(height: 16),

                // Footer Row
                Container(
                  padding: const EdgeInsets.only(top: 16),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: const Color(0xFFF0F0F0), width: 1),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Total Price
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _tr('order.total', 'Total'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF757575),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${order.totalPrice.toStringAsFixed(2)} ${_tr('currency.mad', 'MAD')}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      ),

                      // Delivery Time or Delivered Date
                      if (order.status == OrderStatus.delivered)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.green.shade100),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _tr('orders_page.delivered', 'Delivered'),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.green.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _formatDate(order.updatedAt),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.green,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primary.withOpacity(0.1),
                                const Color(0xFFFF8E53).withOpacity(0.05),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.timer_rounded,
                                  size: 9,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _getDeliveryEstimate(order.status),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF333333),
                                    ),
                                  ),
                                  Text(
                                    _tr('order.estimated', 'Estimated'),
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: const Color(
                                        0xFF757575,
                                      ).withOpacity(0.8),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showModernOrderDetails(ClientOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderDetailsPage(
          order: order,
          getUniqueStores: _getUniqueStores,
          buildOrderItem: _buildActiveStyleOrderItem,
        ),
      ),
    );
  }

  Widget _buildActiveStyleOrderItem(ClientOrderItem item, bool showStoreName) {
    final isPackChild = item.sourceType == 'pack_item';
    final showPricing = !isPackChild;
    final hasUnitDiscount =
        item.baseUnitPrice > 0 && item.baseUnitPrice > item.finalUnitPrice;
    final hasLineDiscount = item.lineDiscountAmount > 0;
    final itemDiscountPercent = hasUnitDiscount
        ? (((item.baseUnitPrice - item.finalUnitPrice) / item.baseUnitPrice) * 100)
              .round()
        : 0;
    final showBusinessName =
        showStoreName &&
        item.businessName.trim().isNotEmpty &&
        !order_home.isUnknownStoreName(item.businessName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: const Color(0xFFF5F5F5),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: item.productImage.isNotEmpty
                      ? CustomNetworkImage(
                          imageUrl: _resolveImageUrl(item.productImage),
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          placeholder: 'default',
                        )
                      : const Icon(Icons.fastfood, color: Color(0xFFCCCCCC)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    if (showBusinessName)
                      Text(
                        item.businessName,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF757575),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showPricing) ...[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${item.unitPrice.toStringAsFixed(2)} ${_tr('currency.dh', 'DH')}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    if (hasUnitDiscount)
                                      Text(
                                        '${item.baseUnitPrice.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF757575),
                                          decoration: TextDecoration.lineThrough,
                                        ),
                                      ),
                                  ],
                                ),
                                if (hasLineDiscount)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '${_tr('order.offer_applied', 'Offer applied')} • -${item.lineDiscountAmount.toStringAsFixed(2)} ${_tr('currency.dh', 'DH')} (${itemDiscountPercent > 0 ? '-$itemDiscountPercent%' : '-0%'})',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.green.shade700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            item.quantityLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF757575),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${item.subtotal.toStringAsFixed(2)} ${_tr('currency.dh', 'DH')}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                            ),
                          ),
                        ] else
                          Text(
                            '${item.quantityLabel} • ${_tr('order.included_in_pack', 'Included in pack')}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF757575),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showPricing && item.extras != null && item.extras!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE0E0E0)),
              ),
              child: Column(
                children: item.extras!.values
                    .map(_buildActiveStyleOrderExtra)
                    .toList(),
              ),
            ),
          ],
          const SizedBox(height: 8),
          const Divider(color: Color(0xFFE0E0E0), height: 1),
        ],
      ),
    );
  }

  Widget _buildActiveStyleOrderExtra(ClientOrderExtra extra) {
    final hasDiscount =
        extra.baseUnitPrice > 0 && extra.baseUnitPrice > extra.finalUnitPrice;
    final baseTotal = extra.baseUnitPrice * extra.quantity;
    final extraDiscountPercent = hasDiscount
        ? (((extra.baseUnitPrice - extra.finalUnitPrice) / extra.baseUnitPrice) * 100)
              .round()
        : 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              '+ ${extra.productName} (${extra.quantity}x)',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            fit: FlexFit.loose,
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 5,
              runSpacing: 2,
              children: [
                Text(
                  '+${extra.subtotal.toStringAsFixed(2)} ${_tr('currency.dh', 'DH')}${extraDiscountPercent > 0 ? ' (-$extraDiscountPercent%)' : ''}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4CAF50),
                  ),
                ),
                if (hasDiscount)
                  Text(
                    '+${baseTotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF757575),
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // UPDATED: Order item with CustomNetworkImage
  Widget _buildModernOrderItemWithImage(
    ClientOrderItem item, {
    bool isPackChild = false,
  }) {
    final showPricing = !isPackChild;
    final isPackParent = item.sourceType == 'pack';
    final hasOffer = item.lineDiscountAmount > 0;
    final hasUnitDiscount =
        item.baseUnitPrice > 0 && item.baseUnitPrice > item.finalUnitPrice;
    final itemDiscountPercent = hasUnitDiscount
        ? (((item.baseUnitPrice - item.finalUnitPrice) / item.baseUnitPrice) * 100)
              .round()
        : 0;
    final showBusinessName =
        !isPackChild &&
        item.businessName.trim().isNotEmpty &&
      !order_home.isUnknownStoreName(item.businessName);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF0F0F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Main Item with Image
          Row(
            children: [
              // Product Image - USING CustomNetworkImage
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: const Color(0xFFF8F8F8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CustomNetworkImage(
                    imageUrl: _resolveImageUrl(item.productImage),
                    width: 60,
                    height: 60,
                    fit: BoxFit.cover,
                    placeholder: 'default',
                    borderRadius: BorderRadius.circular(12),
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: const Color(0xFFF0F0F0),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.shopping_bag_rounded,
                            size: 24,
                            color: Color(0xFFCCCCCC),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A1A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (showPricing)
                          ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0F0F0),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                item.quantityLabel,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF757575),
                                ),
                              ),
                            ),
                            if (!isPackParent) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: Wrap(
                                  spacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${item.unitPrice.toStringAsFixed(2)} ${_tr('currency.mad', 'MAD')}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF757575),
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (hasUnitDiscount)
                                      Text(
                                        '${item.baseUnitPrice.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF9E9E9E),
                                          decoration: TextDecoration.lineThrough,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ]
                        else
                          Flexible(
                            child: Text(
                              '${item.quantityLabel} • ${_tr('order.included_in_pack', 'Included in pack')}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF757575),
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                    if (showPricing && hasOffer)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.green.shade200),
                          ),
                          child: Text(
                            '${_tr('order.offer_applied', 'Offer applied')} • -${item.lineDiscountAmount.toStringAsFixed(2)} ${_tr('currency.mad', 'MAD')} (${itemDiscountPercent > 0 ? '-$itemDiscountPercent%' : '-0%'})',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.green.shade700,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    // Show business/store name if available
                    if (showBusinessName)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: const BoxDecoration(
                                color: Color(0xFFF8F8F8),
                                shape: BoxShape.circle,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: _resolveImageUrl(item.businessLogo).isNotEmpty
                                    ? Image.network(
                                        _resolveImageUrl(item.businessLogo),
                                        fit: BoxFit.cover,
                                        errorBuilder:
                                            (context, error, stackTrace) =>
                                                const Icon(
                                                  Icons.storefront_rounded,
                                                  size: 10,
                                                  color: AppColors.primary,
                                                ),
                                      )
                                    : const Icon(
                                        Icons.storefront_rounded,
                                        size: 10,
                                        color: AppColors.primary,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              item.businessName,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (showPricing)
                Text(
                  '${item.subtotal.toStringAsFixed(2)} ${_tr('currency.mad', 'MAD')}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
            ],
          ),

          // Extras
          if (showPricing && item.extras != null && item.extras!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F8F8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.add_circle_outline_rounded,
                        size: 14,
                        color: const Color(0xFF757575),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _tr('order.extras', 'Extras'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF757575),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...item.extras!.values
                      .map((extra) => _buildModernOrderExtra(extra))
                      .toList(),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
  Widget _buildModernOrderExtra(ClientOrderExtra extra) {
    final hasDiscount =
        extra.baseUnitPrice > 0 && extra.baseUnitPrice > extra.finalUnitPrice;
    final baseTotal = extra.baseUnitPrice * extra.quantity;
    final extraDiscountPercent = hasDiscount
        ? (((extra.baseUnitPrice - extra.finalUnitPrice) / extra.baseUnitPrice) * 100)
              .round()
        : 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Center(
              child: Text(
                '+',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  extra.productName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${extra.quantity}x',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF757575),
                  ),
                ),
              ],
            ),
          ),
          Text(
            '+${extra.subtotal.toStringAsFixed(2)} ${_tr('currency.mad', 'MAD')}${extraDiscountPercent > 0 ? ' (-$extraDiscountPercent%)' : ''}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF4CAF50),
            ),
          ),
          if (hasDiscount)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                '+${baseTotal.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF9E9E9E),
                  decoration: TextDecoration.lineThrough,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _getItemsPreview(ClientOrder order) {
    final purchasedItems = _getPurchasedLineItems(order);
    final itemNames = purchasedItems
        .take(2)
        .map((item) => item.productName)
        .toList();
    final preview = itemNames.join(', ');

    if (purchasedItems.length > 2) {
      return '$preview, +${purchasedItems.length - 2} ${_tr('order.more', 'more')}';
    }

    return preview;
  }

  Widget _buildLoadingState() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 3,
      itemBuilder: (context, index) => _buildModernOrderCardSkeleton(),
    );
  }

  Widget _buildModernOrderCardSkeleton() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildSkeletonContainer(120, 16, 8),
                _buildSkeletonContainer(70, 32, 12),
              ],
            ),
            const SizedBox(height: 16),
            _buildSkeletonContainer(double.infinity, 14, 6),
            const SizedBox(height: 8),
            _buildSkeletonContainer(double.infinity, 12, 6),
            const SizedBox(height: 16),
            _buildSkeletonContainer(double.infinity, 50, 12),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSkeletonContainer(40, 12, 4),
                    const SizedBox(height: 4),
                    _buildSkeletonContainer(80, 22, 8),
                  ],
                ),
                _buildSkeletonContainer(120, 40, 10),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonContainer(
    double width,
    double height,
    double borderRadius,
  ) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(borderRadius),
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
                color: AppColors.primary.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 60,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _tr('orders_page.no_orders', 'No Orders'),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _tr(
                'orders_page.no_orders_description',
                'You have no orders at the moment.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: Color(0xFF757575)),
            ),
            const SizedBox(height: 32),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, const Color(0xFFFF8E53)],
                ),
                borderRadius: BorderRadius.circular(25),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(25),
                child: InkWell(
                  onTap: () {
                    Navigator.pop(context);
                  },
                  borderRadius: BorderRadius.circular(25),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.shopping_cart_rounded,
                          size: 20,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _tr('orders_page.start_shopping', 'Start Shopping'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Helper methods
  IconData _getStatusIcon(OrderStatus status) {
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

  Gradient _getStatusGradient(OrderStatus? status) {
    final actualStatus = status ?? OrderStatus.pending;
    switch (actualStatus) {
      case OrderStatus.pending:
        return LinearGradient(
          colors: [primaryYellow, accentYellow],
        );
      case OrderStatus.accepted:
        return LinearGradient(
          colors: [const Color(0xFF2196F3), const Color(0xFF64B5F6)],
        );
      case OrderStatus.delivered:
        return LinearGradient(
          colors: [const Color(0xFF4CAF50), const Color(0xFF81C784)],
        );
      case OrderStatus.cancelled:
        return LinearGradient(
          colors: [const Color(0xFFF44336), const Color(0xFFEF5350)],
        );
    }
  }

  Color _getStatusColor(OrderStatus? status) {
    final actualStatus = status ?? OrderStatus.pending;
    switch (actualStatus) {
      case OrderStatus.pending:
        return const Color(0xFFFF9800);
      case OrderStatus.accepted:
        return const Color(0xFF2196F3);
      case OrderStatus.delivered:
        return const Color(0xFF4CAF50);
      case OrderStatus.cancelled:
        return const Color(0xFFF44336);
    }
  }

  String _getStatusText(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return _tr('order_status.pending', 'Pending');
      case OrderStatus.accepted:
        return _tr('order_status.accepted', 'Accepted');
      case OrderStatus.delivered:
        return _tr('order_status.delivered', 'Delivered');
      case OrderStatus.cancelled:
        return _tr('order_status.cancelled', 'Cancelled');
    }
  }

  String _getDeliveryEstimate(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return '15-25 ${_tr('time.minutes', 'minutes')}';
      case OrderStatus.accepted:
        return '10-20 ${_tr('time.minutes', 'minutes')}';
      case OrderStatus.delivered:
        return _tr('order_status.delivered', 'Delivered');
      case OrderStatus.cancelled:
        return _tr('order_status.cancelled', 'Cancelled');
    }
  }

  String _formatOrderTime(DateTime orderTime) {
    final now = DateTime.now();
    final difference = now.difference(orderTime);

    if (difference.inMinutes < 1) {
      return _tr('time.just_now', 'Just now');
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}${_tr('time.min_short', 'm')}';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}${_tr('time.hour_short', 'h')}';
    } else {
      return '${difference.inDays}${_tr('time.day_short', 'd')}';
    }
  }

  String _formatDetailedTime(DateTime dateTime) {
    final day = dateTime.day.toString().padLeft(2, '0');
    final month = dateTime.month.toString().padLeft(2, '0');
    final year = dateTime.year;
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');

    return '$day/$month/$year • $hour:$minute';
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}
