import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:food_app/core/image_helper.dart';

import '../models/meal_reel.dart';
import 'reel_glass.dart';

/// Liquid-glass sheet for multi-item reels (frosted, not dark).
Future<Set<int>?> showReelItemsSheet({
  required BuildContext context,
  required MealReel reel,
  required List<ReelLinkedItem> items,
}) {
  return showModalBottomSheet<Set<int>>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _ReelItemsSheet(reel: reel, items: items),
  );
}

class _ReelItemsSheet extends ConsumerStatefulWidget {
  const _ReelItemsSheet({required this.reel, required this.items});

  final MealReel reel;
  final List<ReelLinkedItem> items;

  @override
  ConsumerState<_ReelItemsSheet> createState() => _ReelItemsSheetState();
}

class _ReelItemsSheetState extends ConsumerState<_ReelItemsSheet> {
  late final Set<int> _selected;

  @override
  void initState() {
    super.initState();
    _selected = {
      for (var i = 0; i < widget.items.length; i++)
        if (widget.items[i].canAddToCart) i,
    };
  }

  double get _total {
    var sum = 0.0;
    for (final i in _selected) {
      sum += widget.items[i].price ?? 0;
    }
    return sum;
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.reel.isStoreOpen;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: ReelGlassSurface(
        borderRadius: BorderRadius.circular(24),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                widget.reel.restaurantName,
                textAlign: TextAlign.start,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'reels.products_count'.tr(
                  namedArgs: {'count': '${widget.items.length}'},
                ),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final item = widget.items[i];
                    return _ItemRow(
                      item: item,
                      selected: _selected.contains(i),
                      enabled: item.canAddToCart && open,
                      onChanged: (value) {
                        setState(() {
                          if (value) {
                            _selected.add(i);
                          } else {
                            _selected.remove(i);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: !open || _selected.isEmpty
                      ? null
                      : () => Navigator.pop(context, Set<int>.from(_selected)),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    disabledBackgroundColor: Colors.white24,
                    disabledForegroundColor: Colors.white54,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: Text(
                    open
                        ? 'reels.add_all_total'.tr(
                            namedArgs: {
                              'total': '${_total.round()}',
                            },
                          )
                        : 'common.closed_now'.tr(),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final ReelLinkedItem item;
  final bool selected;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = item.isPack
        ? '${'reels.pack'.tr()}: ${item.name}'
        : item.name;
    final price = item.isVariablePrice
        ? 'reels.price_in_store'.tr()
        : '${(item.price ?? 0).round()} DH';
    final imageUrl = item.image.trim();

    return Material(
      color: Colors.white.withValues(alpha: enabled ? 0.14 : 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: enabled ? () => onChanged(!selected) : null,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: imageUrl.isEmpty
                      ? ColoredBox(
                          color: Colors.white.withValues(alpha: 0.16),
                          child: const Icon(
                            Icons.fastfood_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        )
                      : Image.network(
                          ImageHelper.getImageUrl(imageUrl),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => ColoredBox(
                            color: Colors.white.withValues(alpha: 0.16),
                            child: const Icon(
                              Icons.fastfood_rounded,
                              color: Colors.white70,
                              size: 20,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: enabled ? Colors.white : Colors.white54,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      price,
                      style: TextStyle(
                        color: enabled ? Colors.white : Colors.white54,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Checkbox(
                value: selected,
                onChanged: enabled
                    ? (value) => onChanged(value ?? false)
                    : null,
                activeColor: Colors.white,
                checkColor: Colors.black,
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
