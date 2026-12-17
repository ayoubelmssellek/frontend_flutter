import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/config/feature_flags_defaults.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/services/feature_flags_service.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/providers/order_providers.dart';
import 'order_theme.dart';
import 'order_helpers.dart';
import 'order_help_page.dart';
import '../../pages/home/driver_tracking_map_page.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/gift_delivery_info.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/widgets/gift_delivery_banner.dart';
import 'package:food_app/utils/promo_pricing.dart';
import 'package:food_app/utils/whole_dirham.dart';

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
  bool _loadingFull = false;
  bool _loadFailed = false;

  String _resolveImageUrl(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) {
      return '';
    }

    final normalized = rawPath.replaceAll('\\/', '/').trim();
    final fullUrl = ImageHelper.getImageUrl(normalized);
    return Uri.encodeFull(fullUrl);
  }

  String _getStoreLogoByName(String storeName) {
    final target = storeName.trim().toLowerCase();
    for (final item in _currentOrder.itemsList) {
      if (item.businessName.trim().toLowerCase() == target) {
        final logo = item.businessLogo.trim();
        if (logo.isNotEmpty) {
          return logo;
        }
      }
    }
    return '';
  }

  String _resolveStoreName(String? businessName) {
    final normalized = (businessName ?? '').trim();
    return normalized.isEmpty ? orderTr('order.store', 'Store') : normalized;
  }

  @override
  void initState() {
    super.initState();
    _currentOrder = widget.order;
    if (widget.order.items.isEmpty && widget.order.id > 0) {
      _loadingFull = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadFullOrder();
      });
    } else {
      _refreshOrderData();
    }
  }

  Future<void> _loadFullOrder() async {
    try {
      final full = await ref
          .read(orderRepositoryProvider)
          .getOrderDetails(widget.order.id);
      if (!mounted) return;
      if (full.isEmpty) {
        setState(() {
          _loadingFull = false;
          _loadFailed = true;
        });
        return;
      }
      ref.read(activeClientOrdersProvider.notifier).upsertOrder(full);
      setState(() {
        _currentOrder = full;
        _loadingFull = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingFull = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _refreshOrderData() async {
    final clientId = ref.read(clientIdProvider);
    if (clientId == 0) return;

    await ref.read(clientOrdersProvider.notifier).refreshClientOrders(clientId);

    if (!mounted) return;

    final ordersAsync = ref.read(clientOrdersProvider);
    ordersAsync.whenData((state) {
      final freshOrder = state.orders.firstWhere(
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

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryYellow, accentYellow],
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
          if (!_loadingFull)
            IconButton(
              tooltip: orderTr('order.help', 'Help'),
              onPressed: _openHelpPage,
              icon: const Icon(Icons.help_outline_rounded, color: black),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loadingFull
          ? _buildDetailsSkeleton()
          : _loadFailed
              ? _buildLoadFailed()
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _buildStatusOneLine(),
                    const SizedBox(height: 12),
                    _buildStoreCard(stores),
                    if (_hasLocationDetails) ...[
                      const SizedBox(height: 12),
                      _buildGiftBanner(),
                      _buildLocationDetailsCard(),
                    ],
                    if (_hasOrderNotes) ...[
                      const SizedBox(height: 12),
                      _buildOrderNotesCard(),
                    ],
                    const SizedBox(height: 12),
                    if (_currentOrder.deliveryDriver != null) ...[
                      _buildDriverCard(),
                      ListenableBuilder(
                        listenable: FeatureFlagsService.instance,
                        builder: (context, _) {
                          final showTrack =
                              _currentOrder.status == OrderStatus.accepted &&
                                  FeatureFlagsService.instance.isOn(
                                    FeatureFlagKeys.clientTrackDriver,
                                  );
                          if (!showTrack) return const SizedBox.shrink();
                          return Column(
                            children: [
                              const SizedBox(height: 10),
                              _buildTrackDriverButton(),
                            ],
                          );
                        },
                      ),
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

  Widget _buildDetailsSkeleton() {
    Widget bone({
      double height = 16,
      double? width,
      BorderRadius? radius,
    }) {
      return Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: const Color(0xFFE8E8E8),
          borderRadius: radius ?? BorderRadius.circular(10),
        ),
      );
    }

    Widget card({required Widget child}) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      );
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        card(
          child: Row(
            children: [
              bone(height: 40, width: 40, radius: BorderRadius.circular(12)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bone(height: 14, width: 140),
                    const SizedBox(height: 8),
                    bone(height: 12, width: 90),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              bone(height: 14, width: 100),
              const SizedBox(height: 12),
              bone(height: 12),
              const SizedBox(height: 8),
              bone(height: 12, width: 180),
            ],
          ),
        ),
        const SizedBox(height: 12),
        card(
          child: Column(
            children: List.generate(3, (i) {
              return Padding(
                padding: EdgeInsets.only(bottom: i == 2 ? 0 : 12),
                child: Row(
                  children: [
                    bone(
                      height: 56,
                      width: 56,
                      radius: BorderRadius.circular(10),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bone(height: 13),
                          const SizedBox(height: 8),
                          bone(height: 12, width: 100),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 12),
        card(
          child: Column(
            children: [
              bone(height: 12),
              const SizedBox(height: 10),
              bone(height: 12),
              const SizedBox(height: 10),
              bone(height: 14, width: 120),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLoadFailed() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              orderTr('order.errors.unexpected', 'Could not load order'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: black,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _loadingFull = true;
                  _loadFailed = false;
                });
                _loadFullOrder();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: Text(orderTr('common.retry', 'Retry')),
            ),
          ],
        ),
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
                expectedDriverId: _currentOrder.deliveryDriver?.id,
                driverName: _currentOrder.deliveryDriver?.name,
                driverPhone: _currentOrder.deliveryDriver?.phone,
                driverAvatar: _currentOrder.deliveryDriver?.avatar,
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
              color: getOrderStatusColor(
                _currentOrder.status,
              ).withOpacity(0.12),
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
    final primaryLogoUrl = stores.isNotEmpty
        ? _resolveImageUrl(_getStoreLogoByName(stores.first))
        : '';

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
              children: stores.map((store) {
                final logoUrl = _resolveImageUrl(_getStoreLogoByName(store));
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: greyBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: lightGrey),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: logoUrl.isNotEmpty
                              ? Image.network(
                                  logoUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const Icon(
                                        Icons.storefront_rounded,
                                        size: 12,
                                        color: primaryYellow,
                                      ),
                                )
                              : const Icon(
                                  Icons.storefront_rounded,
                                  size: 12,
                                  color: primaryYellow,
                                ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        store,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: black,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildDriverCard() {
    final driver = _currentOrder.deliveryDriver!;
    final avatarUrl = _resolveImageUrl(driver.avatar);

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
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: avatarUrl.isNotEmpty
                  ? Image.network(
                      avatarUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return Icon(
                          Icons.delivery_dining_rounded,
                          color: Colors.green.shade700,
                          size: 24,
                        );
                      },
                    )
                  : Icon(
                      Icons.delivery_dining_rounded,
                      color: Colors.green.shade700,
                      size: 24,
                    ),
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
    final gift = _giftInfo;
    final address = _currentOrder.address.trim();
    final hasExtra = (_currentOrder.locationName?.trim().isNotEmpty ?? false) ||
        (_currentOrder.floor?.trim().isNotEmpty ?? false) ||
        (_currentOrder.buildingName?.trim().isNotEmpty ?? false) ||
        (gift.addressNotes?.trim().isNotEmpty ?? false);
    if (gift.isGift) {
      // Address is already on the someone-else banner; only show card for extras.
      return hasExtra;
    }
    return address.isNotEmpty || hasExtra;
  }

  GiftDeliveryInfo get _giftInfo => GiftDeliveryInfo.fromPayload(
        isGift: _currentOrder.isGift,
        recipientName: _currentOrder.recipientName,
        recipientPhone: _currentOrder.recipientPhone,
        locationNotes: _currentOrder.locationNotes,
        senderName: _giftYouLabel(),
        recipientAddress: _currentOrder.address,
      );

  String _giftYouLabel() {
    try {
      final t = 'gift_delivery.you'.tr();
      return t == 'gift_delivery.you' ? 'You' : t;
    } catch (_) {
      return 'You';
    }
  }

  Widget _buildGiftBanner() {
    final gift = _giftInfo;
    if (!gift.isGift) return const SizedBox.shrink();
    return GiftDeliveryBanner(info: gift);
  }

  bool get _hasOrderNotes => _currentOrder.notes?.trim().isNotEmpty ?? false;

  Widget _buildLocationDetailsCard() {
    final gift = _giftInfo;
    final address = _currentOrder.address.trim();
    final locationName = _currentOrder.locationName?.trim();
    final floor = _currentOrder.floor?.trim();
    final building = _currentOrder.buildingName?.trim();
    final notes = gift.addressNotes?.trim();
    // Gift banner already shows the drop-off address under To — skip duplicate.
    final showAddress = address.isNotEmpty && !gift.isGift;

    if (!showAddress &&
        (locationName == null || locationName.isEmpty) &&
        (floor == null || floor.isEmpty) &&
        (building == null || building.isEmpty) &&
        (notes == null || notes.isEmpty)) {
      return const SizedBox.shrink();
    }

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
          if (showAddress) ...[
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
            _buildMetaRow(orderTr('order.floor', 'Floor'), floor),
          ],
          if (building != null && building.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildMetaRow(orderTr('order.building_name', 'Building'), building),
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

  Widget _buildOrderNotesCard() {
    final notes = _currentOrder.notes?.trim() ?? '';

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
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.sticky_note_2_outlined,
                  color: primaryYellow,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                orderTr('order.additional_notes', 'Additional Notes'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: black,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            notes,
            style: const TextStyle(
              fontSize: 13,
              color: black,
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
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
    final itemCount = _currentOrder.itemCount > 0
        ? _currentOrder.itemCount
        : _currentOrder.topLevelItemCount;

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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                orderTr('order.items', 'Items'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: black,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: greyBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: lightGrey),
                ),
                child: Text(
                  '$itemCount',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: black,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ..._buildOrderItemsWithPacks(),
        ],
      ),
    );
  }

  Widget _buildStoreSectionCard({
    required String storeName,
    required String storeLogo,
    required double subtotal,
    required List<Widget> children,
  }) {
    final logoUrl = _resolveImageUrl(storeLogo);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: lightGrey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: logoUrl.isNotEmpty
                      ? Image.network(
                          logoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Icon(
                              Icons.storefront_rounded,
                              size: 18,
                              color: primaryYellow,
                            );
                          },
                        )
                      : const Icon(
                          Icons.storefront_rounded,
                          size: 18,
                          color: primaryYellow,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  storeName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: black,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    orderTr('order.store_total', 'Store total'),
                    style: const TextStyle(
                      fontSize: 10,
                      color: greyText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${subtotal.mad} ${orderTr('currency.dh', 'DH')}',
                    style: const TextStyle(
                      fontSize: 14,
                      color: secondaryRed,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  List<Widget> _buildOrderItemsWithPacks() {
    final standalone = <ClientOrderItem>[];
    final groupedByPack = <String, List<ClientOrderItem>>{};
    final packParents = <String, ClientOrderItem>{};
    final packOrder = <String>[];
    final storeChildren = <String, List<Widget>>{};
    final storeTotals = <String, double>{};
    final storeLogos = <String, String>{};

    void addStoreEntry({
      required String storeName,
      required String storeLogo,
      required Widget child,
      required double subtotal,
    }) {
      storeChildren.putIfAbsent(storeName, () => <Widget>[]).add(child);
      storeTotals[storeName] = (storeTotals[storeName] ?? 0) + subtotal;
      if ((storeLogos[storeName] ?? '').isEmpty &&
          storeLogo.trim().isNotEmpty) {
        storeLogos[storeName] = storeLogo;
      }
    }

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

    for (final key in packOrder) {
      final packItems = groupedByPack[key] ?? const <ClientOrderItem>[];
      final packParent = packParents[key];
      if (packParent == null) continue;

      final storeName = _resolveStoreName(packParent.businessName);
      addStoreEntry(
        storeName: storeName,
        storeLogo: packParent.businessLogo,
        subtotal: packParent.subtotal,
        child: Container(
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
              _buildClientStyleOrderItem(packParent),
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
                ...packItems.map(_buildClientStyleOrderItem),
              ],
            ],
          ),
        ),
      );
    }

    for (final item in standalone) {
      addStoreEntry(
        storeName: _resolveStoreName(item.businessName),
        storeLogo: item.businessLogo,
        subtotal: item.subtotal,
        child: _buildClientStyleOrderItem(item),
      );
    }

    return storeChildren.entries
        .map(
          (entry) => _buildStoreSectionCard(
            storeName: entry.key,
            storeLogo: storeLogos[entry.key] ?? '',
            subtotal: storeTotals[entry.key] ?? 0,
            children: entry.value,
          ),
        )
        .toList();
  }

  Widget _buildClientStyleOrderItem(ClientOrderItem item) {
    final isPackChild = item.sourceType == 'pack_item';
    final showPricing = !isPackChild;
    final hasUnitDiscount =
        item.baseUnitPrice > 0 && item.baseUnitPrice > item.finalUnitPrice;
    final hasLineDiscount = item.lineDiscountAmount > 0;
    final itemDiscountPercent = hasUnitDiscount
        ? (((item.baseUnitPrice - item.finalUnitPrice) / item.baseUnitPrice) *
                  100)
              .round()
        : 0;

    final imageUrl = _resolveImageUrl(item.productImage);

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
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Icon(
                              Icons.fastfood,
                              color: Color(0xFFCCCCCC),
                            );
                          },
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
                    if (item.hasOfferTarget) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.green.withOpacity(0.18),
                          ),
                        ),
                        child: Text(
                          _formatOfferTarget(item),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ),
                    ],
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
                                      item.isVariablePrice
                                          ? formatOrderBudgetHint(
                                              isVariablePrice: true,
                                              budgetAmount:
                                                  item.resolvedBudgetAmount,
                                            )
                                          : '${item.unitPrice.mad} ${orderTr('currency.dh', 'DH')}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    if (hasUnitDiscount && !item.isVariablePrice)
                                      Text(
                                        '${item.baseUnitPrice.mad}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF757575),
                                          decoration:
                                              TextDecoration.lineThrough,
                                        ),
                                      ),
                                  ],
                                ),
                                if (hasLineDiscount)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '${orderTr('order.offer_applied', 'Offer applied')} • -${item.lineDiscountAmount.mad} ${orderTr('currency.dh', 'DH')} (${itemDiscountPercent > 0 ? '-$itemDiscountPercent%' : '-0%'})',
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
                          if (item.quantityLabel.isNotEmpty) ...[
                            Text(
                              item.quantityLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF757575),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Text(
                            '${item.subtotal.mad} ${orderTr('currency.dh', 'DH')}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                            ),
                          ),
                        ] else
                          Text(
                            item.quantityLabel.isNotEmpty
                                ? '${item.quantityLabel} • ${orderTr('order.included_in_pack', 'Included in pack')}'
                                : orderTr('order.included_in_pack', 'Included in pack'),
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
          if (showPricing &&
              item.extras != null &&
              item.extras!.isNotEmpty) ...[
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
                    .map(_buildClientStyleOrderExtra)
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

  Widget _buildClientStyleOrderExtra(ClientOrderExtra extra) {
    final hasDiscount =
        extra.baseUnitPrice > 0 && extra.baseUnitPrice > extra.finalUnitPrice;
    final baseTotal = extra.baseUnitPrice * extra.quantity;
    final extraDiscountPercent = hasDiscount
        ? (((extra.baseUnitPrice - extra.finalUnitPrice) /
                      extra.baseUnitPrice) *
                  100)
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
                  '+${extra.subtotal.mad} ${orderTr('currency.dh', 'DH')}${extraDiscountPercent > 0 ? ' (-$extraDiscountPercent%)' : ''}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4CAF50),
                  ),
                ),
                if (hasDiscount)
                  Text(
                    '+${baseTotal.mad}',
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

  Widget _buildSummaryCard() {
    final currency = orderTr('currency.dh', 'DH');
    final promoLines = PromoPriceLines.of(
      subtotal: _currentOrder.subtotalPrice,
      discountAmount: _currentOrder.discountAmount,
      promoDiscount: _currentOrder.promoDiscount,
      promoScope: _currentOrder.promoScope,
      promoStoreName: _currentOrder.promoStoreName,
    );
    final subtotal = promoLines.subtotal > 0
        ? promoLines.subtotal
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
            promoLines.discount > 0
                ? orderTr(
                    'order.subtotal_before_discount',
                    'Subtotal before discounts',
                  )
                : orderTr('order.subtotal', 'Subtotal'),
            '${subtotal.mad} $currency',
          ),
          const SizedBox(height: 10),
          _buildSummaryRow(
            orderTr('order.delivery_fee', 'Delivery Fee'),
            '${_currentOrder.deliveryFee.mad} $currency',
          ),
          const SizedBox(height: 10),
          _buildSummaryRow(
            orderTr('order.service_fee', 'Service Fee'),
            '${_currentOrder.serviceFee.mad} $currency',
          ),
          if (_currentOrder.collectFee > 0.009) ...[
            const SizedBox(height: 10),
            _buildSummaryRow(
              orderTr('order.collect_fee', 'Collect Fee'),
              '${_currentOrder.collectFee.mad} $currency',
            ),
          ],
          if (promoLines.discount > 0) ...[
            const SizedBox(height: 10),
            _buildSummaryRow(
              orderTr('order.discount', 'Discount'),
              '-${promoLines.discount.mad} $currency',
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
          if (promoLines.appliesTo.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildSummaryRow(
              orderTr('checkout.promo_applies_to', 'Applies to'),
              promoLines.appliesTo,
              valueColor: Colors.green.shade700,
            ),
          ],
          const SizedBox(height: 12),
          Divider(color: lightGrey, height: 1),
          const SizedBox(height: 12),
          _buildSummaryRow(
            orderTr('order.total', 'Total'),
            '${_currentOrder.totalPrice.mad} $currency',
            isTotal: true,
          ),
        ],
      ),
    );
  }

  String _formatOfferTarget(ClientOrderItem item) {
    final type = (item.offerTargetType ?? '').trim().toLowerCase();
    final name = (item.offerTargetName ?? '').trim();

    String typeLabel;
    switch (type) {
      case 'category':
        typeLabel = orderTr('order.offer_target_category', 'Category');
        break;
      case 'listing':
        typeLabel = orderTr('order.offer_target_listing', 'Product');
        break;
      case 'owner':
        typeLabel = orderTr('order.offer_target_owner', 'Store');
        break;
      default:
        typeLabel = orderTr('order.offer_applied', 'Offer applied');
        break;
    }

    if (name.isEmpty)
      return '${orderTr('order.offer_applied', 'Offer applied')} • $typeLabel';
    return '${orderTr('order.offer_applied', 'Offer applied')} • $typeLabel: $name';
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
