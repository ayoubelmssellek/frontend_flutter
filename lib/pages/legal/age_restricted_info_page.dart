import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';

String _infoTr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

/// Legal / product information for age-restricted (18+) catalogs.
class AgeRestrictedInfoPage extends StatelessWidget {
  const AgeRestrictedInfoPage({super.key, this.minAge = 18});

  final int minAge;

  @override
  Widget build(BuildContext context) {
    final paragraphs = <String>[
      _infoTr(
        'age_gate.info_p1',
        'By checking the confirmation box, you declare that you are of legal age '
        'to view and order age-restricted products (including tobacco and related items) '
        'under the laws that apply where you are.',
      ),
      _infoTr(
        'age_gate.info_p2',
        'Uniqque may refuse delivery if you cannot prove your identity and legal age '
        'when requested. If an order is cancelled for that reason, you remain responsible '
        'for the product cost and any applicable cancellation fees.',
      ),
      _infoTr(
        'age_gate.info_p3',
        'You must respect local municipal hours for restricted product sales. '
        'Orders placed outside those hours may be refused without liability for Uniqque.',
      ),
      _infoTr(
        'age_gate.info_p4',
        'You must not transfer your account to a minor or any vulnerable person. '
        'Uniqque is not responsible for illegal use of an account by someone else.',
      ),
      _infoTr(
        'age_gate.info_p5',
        'Uniqque does not recommend or promote the consumption of tobacco or other '
        'age-restricted products. Content is shown only after you confirm legal age.',
      ).replaceAll('{age}', '$minAge'),
    ];

    return Scaffold(
      backgroundColor: AppColors.pageBg,
      appBar: AppChrome.bar(
        title: Text(
          _infoTr('age_gate.info_title', 'Age-restricted products'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text(
            _infoTr('age_gate.info_heading', 'Important information'),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 16),
          for (final p in paragraphs) ...[
            Text(
              p,
              textAlign: TextAlign.justify,
              style: const TextStyle(
                fontSize: 15,
                height: 1.55,
                color: AppColors.body,
              ),
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
