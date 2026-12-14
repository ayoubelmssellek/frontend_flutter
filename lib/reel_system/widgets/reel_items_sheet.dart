import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/meal_reel.dart';

/// Frosted sheet for multi-item reels. Glass on the sheet only; rows are flat.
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
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.72),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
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
                  const SizedBox(height: 12),
                  for (var i = 0; i < widget.items.length; i++)
                    _ItemRow(
                      item: widget.items[i],
                      selected: _selected.contains(i),
                      enabled: widget.items[i].canAddToCart && open,
                      onChanged: (value) {
                        setState(() {
                          if (value) {
                            _selected.add(i);
                          } else {
                            _selected.remove(i);
                          }
                        });
                      },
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

    return InkWell(
      onTap: enabled ? () => onChanged(!selected) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Checkbox(
              value: selected,
              onChanged: enabled
                  ? (value) => onChanged(value ?? false)
                  : null,
              activeColor: Colors.white,
              checkColor: Colors.black,
              side: const BorderSide(color: Colors.white70),
            ),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: enabled ? Colors.white : Colors.white54,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              price,
              style: TextStyle(
                color: enabled ? Colors.white : Colors.white54,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
