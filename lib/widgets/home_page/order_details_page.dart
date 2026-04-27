import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/providers/feature_flags_provider.dart';
import 'package:food_app/providers/order_providers.dart';
import 'order_theme.dart';
import 'order_helpers.dart';
import 'order_help_page.dart';
import '../../pages/home/driver_tracking_map_page.dart';

class OrderDetailsPage extends ConsumerStatefulWidget {
  final ClientOrder order;
  final List<String> Function(ClientOrder) getUniqueStores;
  final Widget Function(ClientOrderItem, bool) buildOrderItem;

  const OrderDetailsPage({
    super.key,
    required this.order,
    required this.getUniqueStores,
    required this.buildOrderItem,
  });

  @override
  ConsumerState<OrderDetailsPage> createState() => _OrderDetailsPageState();
}

class _OrderDetailsPageState extends ConsumerState<OrderDetailsPage> {
  late ClientOrder _currentOrder;

  @override
  void initState() {
    super.initState();
    _currentOrder = widget.order;
    _refreshOrderData();
  }

  Future<void> _refreshOrderData() async {
    final clientId = ref.read(clientIdProvider);
    if (clientId == 0) return;

    await ref.read(clientOrdersProvider.notifier).refreshClientOrders(clientId);

    if (!mounted) return;

    final ordersAsync = ref.read(clientOrdersProvider);
    ordersAsync.whenData((orders) {
      final freshOrder = orders.firstWhere(
        (o) => o.id == _currentOrder.id,
        orElse: () => _currentOrder,
      );
      if (mounted) {
        setState(() => _currentOrder = freshOrder);
      }
    });
  }

  Future<void> _openHelpPage() async {
    final cancelled = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => OrderHelpPage(order: _currentOrder)),
    );

    if (cancelled == true && mounted) {
      await _refreshOrderData();
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stores = widget.getUniqueStores(_currentOrder);
    final featureFlagsAsync = ref.watch(featureFlagsProvider);

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFCFC000), Color(0xFFFFD600)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, color: black),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          '#${_currentOrder.displayOrderId}',
          style: const TextStyle(
            color: black,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: orderTr('order.help', 'Help'),
            onPressed: _openHelpPage,
            icon: const Icon(Icons.help_outline_rounded, color: black),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _buildStatusOneLine(),
          const SizedBox(height: 12),
          _buildStoreCard(stores),
          if (_hasLocationDetails) ...[
            const SizedBox(height: 12),
            _buildLocationDetailsCard(),
          ],
          const SizedBox(height: 12),
          if (_currentOrder.deliveryDriver != null) ...[
            _buildDriverCard(),
            if (_currentOrder.status == OrderStatus.accepted) ...[
              const SizedBox(height: 10),
              featureFlagsAsync.when(
                data: (flags) {
                  if (!flags.showTrackOrder) return const SizedBox.shrink();
                  return _buildTrackDriverButton();
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
            ],
            const SizedBox(height: 12),
          ],
          _buildItemsCard(),
          const SizedBox(height: 12),
          _buildSummaryCard(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildTrackDriverButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DriverTrackingMapPage(
                orderId: _currentOrder.id,
                orderLabel: '#${_currentOrder.displayOrderId}',
                driverName: _currentOrder.deliveryDriver?.name,
                driverPhone: _currentOrder.deliveryDriver?.phone,
                destinationLabel: _currentOrder.locationName,
                destinationAddress: _currentOrder.address,
                destinationLat: _currentOrder.latitude,
                destinationLng: _currentOrder.longitude,
              ),
            ),
          );
        },
        icon: const Icon(Icons.near_me_rounded, size: 18),
        label: Text(orderTr('order.track_driver', 'Track Driver')),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF1E88E5),
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusOneLine() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: getOrderStatusColor(_currentOrder.status).withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              getOrderStatusIcon(_currentOrder.status),
              color: getOrderStatusColor(_currentOrder.status),
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              getOrderStatusText(_currentOrder.status),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: getOrderStatusColor(_currentOrder.status),
                letterSpacing: 0.2,
              ),
            ),
          ),
          if (_currentOrder.createdAt != null)
            Text(
              formatOrderDateTime(_currentOrder.createdAt!),
              style: const TextStyle(
                fontSize: 11,
                color: greyText,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStoreCard(List<String> stores) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: primaryYellow,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                orderTr('order.stores', 'Stores'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: black,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (stores.isEmpty)
            Text(
              orderTr('order.not_available', 'Not available'),
              style: const TextStyle(fontSize: 13, color: greyText),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: stores
                  .map(
                    (store) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: greyBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: lightGrey),
                      ),
                      child: Text(
                        store,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: black,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildDriverCard() {
    final driver = _currentOrder.deliveryDriver!;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.delivery_dining_rounded,
              color: Colors.green.shade700,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  orderTr('order.delivery_driver', 'Driver'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: greyText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  driver.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: black,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool get _hasLocationDetails {
    return _currentOrder.address.trim().isNotEmpty ||
        (_currentOrder.locationName?.trim().isNotEmpty ?? false) ||
        (_currentOrder.floor?.trim().isNotEmpty ?? false) ||
        (_currentOrder.buildingName?.trim().isNotEmpty ?? false) ||
        (_currentOrder.locationNotes?.trim().isNotEmpty ?? false);
  }

  Widget _buildLocationDetailsCard() {
    final address = _currentOrder.address.trim();
    final locationName = _currentOrder.locationName?.trim();
    final floor = _currentOrder.floor?.trim();
    final building = _currentOrder.buildingName?.trim();
    final notes = _currentOrder.locationNotes?.trim();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.location_city_rounded,
                  color: Colors.blue,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                orderTr('order.location_details', 'Location Details'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: black,
                ),
              ),
            ],
          ),
          if (address.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildMetaRow(orderTr('order.address', 'Address'), address),
          ],
          if (locationName != null && locationName.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildMetaRow(
              orderTr('order.location_name', 'Location'),
              locationName,
            ),
          ],
          if (floor != null && floor.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildMetaRow(
              orderTr('order.floor', 'Floor'),
              floor,
            ),
          ],
          if (building != null && building.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildMetaRow(
              orderTr('order.building_name', 'Building'),
              building,
            ),
          ],
          if (notes != null && notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildMetaRow(
              orderTr('order.location_notes', 'Location Notes'),
              notes,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetaRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            '$label:',
            style: const TextStyle(
              fontSize: 12,
              color: greyText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              color: black,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildItemsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            orderTr('order.items', 'Items'),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: black,
            ),
          ),
          const SizedBox(height: 12),
          ..._buildOrderItemsWithPacks(),
        ],
      ),
    );
  }

  List<Widget> _buildOrderItemsWithPacks() {
    final standalone = <ClientOrderItem>[];
    final groupedByPack = <String, List<ClientOrderItem>>{};
    final packParents = <String, ClientOrderItem>{};
    final packOrder = <String>[];

    for (final item in _currentOrder.items.values) {
      if (!item.isPackItem) {
        standalone.add(item);
        continue;
      }

      final key = item.packGroupKey;
      if (!groupedByPack.containsKey(key)) {
        groupedByPack[key] = <ClientOrderItem>[];
        packOrder.add(key);
      }

      if (item.sourceType == 'pack') {
        packParents[key] = item;
      } else {
        groupedByPack[key]!.add(item);
      }
    }

    final widgets = <Widget>[];

    for (final key in packOrder) {
      final packItems = groupedByPack[key] ?? const <ClientOrderItem>[];
      final packParent = packParents[key];
      if (packParent == null) continue;

      widgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.amber.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${orderTr('order.pack_label', 'Pack')}: ${packParent.packDisplayName}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.amber.shade900,
                ),
              ),
              const SizedBox(height: 8),
              widget.buildOrderItem(packParent, true),
              if (packItems.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  orderTr('order.included_products', 'Included products'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 6),
                ...packItems.map((item) => widget.buildOrderItem(item, false)),
              ],
            ],
          ),
        ),
      );
    }

    widgets.addAll(standalone.map((item) => widget.buildOrderItem(item, true)));
    return widgets;
  }

  Widget _buildSummaryCard() {
    final currency = orderTr('currency.dh', 'DH');
    final subtotal = _currentOrder.subtotalPrice > 0
        ? _currentOrder.subtotalPrice
        : _currentOrder.totalPrice;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          _buildSummaryRow(
            orderTr('order.subtotal', 'Subtotal'),
            '${subtotal.toStringAsFixed(2)} $currency',
          ),
          if (_currentOrder.discountAmount > 0) ...[
            const SizedBox(height: 10),
            _buildSummaryRow(
              orderTr('order.discount', 'Discount'),
              '-${_currentOrder.discountAmount.toStringAsFixed(2)} $currency',
              valueColor: Colors.green.shade700,
            ),
          ],
          if ((_currentOrder.promoCode ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildSummaryRow(
              orderTr('order.promo_code', 'Promo code'),
              _currentOrder.promoCode!.trim(),
              valueColor: Colors.green.shade700,
            ),
          ],
          const SizedBox(height: 10),
          _buildSummaryRow(
            orderTr('order.delivery_fee', 'Delivery Fee'),
            '${_currentOrder.deliveryFee.toStringAsFixed(2)} $currency',
          ),
          if (_currentOrder.serviceFee > 0) ...[
            const SizedBox(height: 10),
            _buildSummaryRow(
              orderTr('order.service_fee', 'Service Fee'),
              '${_currentOrder.serviceFee.toStringAsFixed(2)} $currency',
            ),
          ],
          const SizedBox(height: 12),
          Divider(color: lightGrey, height: 1),
          const SizedBox(height: 12),
          _buildSummaryRow(
            orderTr('order.total', 'Total'),
            '${_currentOrder.totalPrice.toStringAsFixed(2)} $currency',
            isTotal: true,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool isTotal = false,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isTotal ? 16 : 14,
            fontWeight: isTotal ? FontWeight.w800 : FontWeight.w600,
            color: isTotal ? black : greyText,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isTotal ? 18 : 14,
            fontWeight: FontWeight.w800,
            color: valueColor ?? (isTotal ? secondaryRed : black),
          ),
        ),
      ],
    );
  }
}
