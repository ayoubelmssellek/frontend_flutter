import 'package:food_app/theme/app_colors.dart';
// // widgets/checkout/order_processing_widget.dart
// import 'package:flutter/material.dart';
// import 'package:easy_localization/easy_localization.dart';

// class OrderProcessingWidget extends StatelessWidget {
//   final bool isSubmitting;
//   final double total;
//   final VoidCallback onProcessOrder;

//   const OrderProcessingWidget({
//     super.key,
//     required this.isSubmitting,
//     required this.total,
//     required this.onProcessOrder,
//   });

//   String _tr(String key, String fallback) {
//     try {
//       final translation = key.tr();
//       return translation == key ? fallback : translation;
//     } catch (e) {
//       return fallback;
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return ElevatedButton(
//       onPressed: isSubmitting ? null : onProcessOrder,
//       style: ElevatedButton.styleFrom(
//         backgroundColor: isSubmitting 
//             ? const Color(0xFFF0F0F0) // lightGrey
//             : AppColors.primary, // secondaryRed
//         padding: const EdgeInsets.symmetric(vertical: 14),
//         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
//         elevation: 2,
//       ),
//       child: isSubmitting
//           ? Row(
//               mainAxisAlignment: MainAxisAlignment.center,
//               children: [
//                 const SizedBox(
//                   width: 16,
//                   height: 16,
//                   child: CircularProgressIndicator(
//                     strokeWidth: 2,
//                     color: Color(0xFF666666), // greyText
//                   ),
//                 ),
//                 const SizedBox(width: 8),
//                 Text(
//                   _tr('order_processing.processing_order', 'Processing Order...'),
//                   style: const TextStyle(
//                     fontSize: 14, 
//                     fontWeight: FontWeight.w700,
//                     color: Color(0xFF666666), // greyText
//                   ),
//                 ),
//               ],
//             )
//           : Row(
//               mainAxisAlignment: MainAxisAlignment.center,
//               children: [
//                 const Icon(Icons.shopping_bag_outlined, size: 18, color: Color(0xFFFFFFFF)), // white
//                 const SizedBox(width: 6),
//                 Text(
//                   '${_tr('order_processing.place_order', 'Place Order')} - ${total.toStringAsFixed(2)} MAD',
//                   style: const TextStyle(
//                     fontSize: 14, 
//                     fontWeight: FontWeight.w700,
//                     color: Color(0xFFFFFFFF), // white
//                   ),
//                 ),
//               ],
//             ),
//     );
//   }
// }

// class LoginToOrderWidget extends StatelessWidget {
//   final VoidCallback onContinueBrowsing;
//   final VoidCallback onLogin;

//   const LoginToOrderWidget({
//     super.key,
//     required this.onContinueBrowsing,
//     required this.onLogin,
//   });

//   String _tr(String key, String fallback) {
//     try {
//       final translation = key.tr();
//       return translation == key ? fallback : translation;
//     } catch (e) {
//       return fallback;
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Row(
//       children: [
//         Expanded(
//           child: OutlinedButton(
//             onPressed: onContinueBrowsing,
//             style: OutlinedButton.styleFrom(
//               padding: const EdgeInsets.symmetric(vertical: 14),
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(12),
//               ),
//               side: const BorderSide(color: Color(0xFFF0F0F0)), // lightGrey
//             ),
//             child: Text(
//               _tr('order_processing.continue_browsing', 'Continue Browsing'),
//               style: const TextStyle(color: Color(0xFF666666)), // greyText
//             ),
//           ),
//         ),
//         const SizedBox(width: 12),
//         Expanded(
//           child: ElevatedButton(
//             onPressed: onLogin,
//             style: ElevatedButton.styleFrom(
//               backgroundColor: AppColors.primary, // secondaryRed
//               padding: const EdgeInsets.symmetric(vertical: 14),
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(12),
//               ),
//             ),
//             child: Text(
//               _tr('order_processing.login_to_order', 'Login to Order'),
//               style: const TextStyle(
//                 color: Color(0xFFFFFFFF), // white
//                 fontSize: 14,
//               ),
//             ),
//           ),
//         ),
//       ],
//     );
//   }
// }