import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/service_requests/handling_label_chips.dart';

/// Shared shopping-list + photos block for drivers (and clients) on requests.
class ServiceRequestShoppingDetails extends StatelessWidget {
  const ServiceRequestShoppingDetails({
    super.key,
    required this.request,
    this.compact = false,
    this.showDescription = true,
  });

  final ServiceRequestModel request;
  final bool compact;
  final bool showDescription;

  @override
  Widget build(BuildContext context) {
    final hasItems = request.hasShoppingItems;
    final hasPhotos = request.photos.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showDescription) ...[
          Text(
            request.description,
            maxLines: compact ? 4 : null,
            overflow: compact ? TextOverflow.ellipsis : TextOverflow.visible,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: AppColors.body,
            ),
          ),
          if (request.handlingLabels.isNotEmpty) ...[
            const SizedBox(height: 8),
            HandlingLabelChips(labels: request.handlingLabels),
          ],
          if (hasItems || hasPhotos) const SizedBox(height: 10),
        ],
        if (!showDescription && request.handlingLabels.isNotEmpty) ...[
          HandlingLabelChips(labels: request.handlingLabels),
          if (hasItems || hasPhotos) const SizedBox(height: 10),
        ],
        if (hasItems) ...[
          Text(
            srTr('shopping_list', 'Shopping list'),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          for (final item in request.items) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ((item['image']?.toString() ?? '').isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CustomNetworkImage(
                        imageUrl: item['image'].toString(),
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        placeholder: 'restaurant',
                      ),
                    )
                  else
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F0F0),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.shopping_bag_outlined,
                        size: 20,
                        color: AppColors.muted,
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['name']?.toString() ??
                              srTr('item', 'Item'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _qtyLine(item),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
        if (hasPhotos) ...[
          if (hasItems) const SizedBox(height: 6),
          Text(
            srTr('photos', 'Photos'),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: request.photos.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                return GestureDetector(
                  onTap: () => _openRequestPhoto(context, request.photos[i]),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CustomNetworkImage(
                      imageUrl: request.photos[i],
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                      placeholder: 'restaurant',
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  void _openRequestPhoto(BuildContext context, String photo) {
    if (ImageHelper.getImageUrl(photo).isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
          ),
          body: Center(
            child: InteractiveViewer(
              child: Image.network(
                ImageHelper.getImageUrl(photo),
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _qtyLine(Map<String, dynamic> item) {
    final qty = item['qty']?.toString() ?? '1';
    final unit = (item['unit']?.toString().trim().isNotEmpty == true)
        ? item['unit'].toString().trim()
        : '';
    final store = item['store']?.toString().trim() ?? '';
    final qtyBit = unit.isEmpty ? qty : '$qty $unit';
    if (store.isEmpty) return qtyBit;
    return '$qtyBit · $store';
  }
}
