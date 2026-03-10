// lib/widgets/checkout/order_notes_card.dart
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyText = Color(0xFF666666);
const Color greyBg = Color(0xFFF8F8F8);
const Color lightGrey = Color(0xFFF0F0F0);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class OrderNotesCard extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool collapsible;

  const OrderNotesCard({
    super.key,
    required this.controller,
    this.focusNode,
    this.collapsible = false,
  });

  @override
  Widget build(BuildContext context) {
    if (collapsible) {
      return Container(
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: primaryYellow.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.edit_note_rounded,
                    color: primaryYellow,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _tr('order_notes.add_delivery_note', 'أضف ملاحظة للتوصيل'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: black,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: greyBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _tr('order_notes.optional', 'اختياري'),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: greyText,
                    ),
                  ),
                ),
              ],
            ),
            children: [
              TextField(
                controller: controller,
                focusNode: focusNode,
                maxLines: 3,
                maxLength: 200,
                style: const TextStyle(
                  fontSize: 14,
                  color: black,
                ),
                decoration: InputDecoration(
                  hintText: _tr(
                    'order_notes.hint',
                    'مثال: رمز الباب، حساسية طعام، طلبات خاصة...',
                  ),
                  hintStyle: TextStyle(
                    color: greyText.withOpacity(0.6),
                    fontSize: 13,
                  ),
                  filled: true,
                  fillColor: greyBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: lightGrey, width: 1),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: primaryYellow, width: 2),
                  ),
                  contentPadding: const EdgeInsets.all(14),
                  counterStyle: TextStyle(
                    fontSize: 11,
                    color: greyText,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: greyText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _tr(
                        'order_notes.info',
                        'سيتم مشاركة ملاحظاتك مع المتجر والموصل',
                      ),
                      style: TextStyle(
                        fontSize: 11,
                        color: greyText,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.edit_note_rounded,
                  color: primaryYellow,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _tr('order_notes.title', 'ملاحظات إضافية'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: black,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: greyBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _tr('order_notes.optional', 'اختياري'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: greyText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Text field
          TextField(
            controller: controller,
            focusNode: focusNode,
            maxLines: 3,
            maxLength: 200,
            style: const TextStyle(
              fontSize: 14,
              color: black,
            ),
            decoration: InputDecoration(
              hintText: _tr(
                'order_notes.hint',
                'مثال: رمز الباب، حساسية طعام، طلبات خاصة...',
              ),
              hintStyle: TextStyle(
                color: greyText.withOpacity(0.6),
                fontSize: 13,
              ),
              filled: true,
              fillColor: greyBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: lightGrey, width: 1),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: primaryYellow, width: 2),
              ),
              contentPadding: const EdgeInsets.all(14),
              counterStyle: TextStyle(
                fontSize: 11,
                color: greyText,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Info tip
          Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 14,
                color: greyText,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _tr(
                    'order_notes.info',
                    'سيتم مشاركة ملاحظاتك مع المتجر والموصل',
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    color: greyText,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}