import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/delivery_driver_model.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/widgets/home_page/image_viewer_dialog.dart';
import 'package:food_app/theme/app_colors.dart';


class DeliveryManSelectionWidget extends ConsumerStatefulWidget {
  final Function(DeliveryDriver) onDeliveryManSelected;

  const DeliveryManSelectionWidget({
    super.key,
    required this.onDeliveryManSelected,
  });

  @override
  ConsumerState<DeliveryManSelectionWidget> createState() =>
      _DeliveryManSelectionWidgetState();
}

class _DeliveryManSelectionWidgetState
    extends ConsumerState<DeliveryManSelectionWidget> {
  String _tr(String key, String fallback) {
    try {
      final translation = key.tr();
      return translation == key ? fallback : translation;
    } catch (e) {
      return fallback;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final current = ref.read(deliveryDriversProvider);
      if (current.hasValue) {
        ref.read(deliveryDriversProvider.notifier).refreshDeliveryDrivers();
      } else {
        ref.read(deliveryDriversProvider.notifier).ensureLoaded();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final deliveryDriversAsync = ref.watch(deliveryDriversProvider);

    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: BoxDecoration(
        color: white,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(24),
                topRight: Radius.circular(24),
              ),
              border: Border(bottom: BorderSide(color: lightGrey, width: 1)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: secondaryRed.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.delivery_dining,
                    color: secondaryRed,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _tr('delivery_selection.title', 'Choose Delivery Partner'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: black,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, size: 20, color: greyText),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: deliveryDriversAsync.when(
              loading: () => _buildLoadingState(),
              error: (error, stack) => _buildErrorState(),
              data: (drivers) {
                final deliveryDriversList = drivers as List<DeliveryDriver>;
                final activeDrivers = deliveryDriversList
                    .where((driver) => driver.isActive)
                    .toList();
                if (activeDrivers.isEmpty) {
                  return _buildEmptyState();
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: activeDrivers.length,
                  itemBuilder: (context, index) {
                    final driver = activeDrivers[index];
                    return _buildDeliveryManCard(driver, context);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryManCard(DeliveryDriver driver, BuildContext context) {
    return GestureDetector(
      onTap: () {
        widget.onDeliveryManSelected(driver);
        Navigator.pop(context);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Delivery Man Avatar with tap to view full image
            GestureDetector(
              onTap: () {
                if (driver.avatar != null && driver.avatar!.isNotEmpty) {
                  showDialog(
                    context: context,
                    builder: (context) => ImageViewerDialog(
                      imageUrl: driver.avatar!,
                      title:
                          driver.name ??
                          _tr('delivery_selection.driver', 'Driver'),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _tr(
                          'delivery_selection.no_picture',
                          'No profile picture available for {name}',
                        ).tr(
                          namedArgs: {
                            'name':
                                driver.name ??
                                _tr(
                                  'delivery_selection.this_driver',
                                  'this driver',
                                ),
                          },
                        ),
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: primaryYellow.withOpacity(0.2),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: black.withOpacity(0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    ClipOval(
                      child: CustomNetworkImage(
                        imageUrl: driver.avatar,
                        width: 60,
                        height: 60,
                        fit: BoxFit.cover,
                        placeholder: 'avatar',
                      ),
                    ),
                    // Zoom icon overlay
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: white,
                          shape: BoxShape.circle,
                          border: Border.all(color: primaryYellow, width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: black.withOpacity(0.1),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.zoom_out_map,
                          size: 10,
                          color: primaryYellow,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Delivery Man Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    driver.name ??
                        _tr(
                          'delivery_selection.unknown_driver',
                          'Unknown Driver',
                        ),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: black,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildRatingSection(driver),
                  const SizedBox(height: 6),
                  _buildDeliveriesInfo(driver),
                ],
              ),
            ),
            // Select Button
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [secondaryRed, Color(0xFFE04B4B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: secondaryRed.withOpacity(0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                _tr('delivery_selection.select', 'Select'),
                style: const TextStyle(
                  color: white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRatingSection(DeliveryDriver driver) {
    final rating = driver.rating ?? 0.0;
    final reviewsCount = driver.reviewsCount ?? 0;

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: primaryYellow,
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Icon(Icons.star, size: 12, color: white),
        ),
        const SizedBox(width: 4),
        Text(
          rating.toStringAsFixed(1),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: black,
          ),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            _tr(
              'delivery_selection.reviews',
              '({count} reviews)',
            ).tr(namedArgs: {'count': reviewsCount.toString()}),
            style: const TextStyle(fontSize: 12, color: greyText),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildDeliveriesInfo(DeliveryDriver driver) {
    final deliveries = driver.totalDeliveries ?? 0;

    return Row(
      children: [
        Icon(Icons.local_shipping, size: 12, color: primaryYellow),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            _tr(
              'delivery_selection.deliveries_this_month',
              '{count} deliveries this week',
            ).tr(namedArgs: {'count': deliveries.toString()}),
            style: const TextStyle(
              fontSize: 12,
              color: greyText,
              fontWeight: FontWeight.w500,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingState() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 3,
      itemBuilder: (context, index) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: lightGrey),
        ),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: lightGrey,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 120,
                    height: 16,
                    decoration: BoxDecoration(
                      color: lightGrey,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 80,
                    height: 14,
                    decoration: BoxDecoration(
                      color: lightGrey,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 100,
                    height: 14,
                    decoration: BoxDecoration(
                      color: lightGrey,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: secondaryRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.error_outline, size: 40, color: secondaryRed),
            ),
            const SizedBox(height: 20),
            Text(
              _tr(
                'delivery_selection.error_title',
                'Failed to load delivery partners',
              ),
              style: TextStyle(
                color: black,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _tr('delivery_selection.error_message', 'Please try again later'),
              style: TextStyle(color: greyText, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: primaryYellow.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.delivery_dining,
                size: 40,
                color: primaryYellow,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _tr(
                'delivery_selection.empty_title',
                'No delivery partners available',
              ),
              style: TextStyle(
                color: black,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _tr(
                'delivery_selection.empty_message',
                'Please check back later',
              ),
              style: TextStyle(color: greyText, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
