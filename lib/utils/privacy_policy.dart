import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
class PrivacyPolicyPage extends StatefulWidget {
  const PrivacyPolicyPage({super.key});

  @override
  State<PrivacyPolicyPage> createState() => _PrivacyPolicyPageState();
}

class _PrivacyPolicyPageState extends State<PrivacyPolicyPage> {
  static const Color _goldColor = Color(0xFFCFC000);
  static const Color _bodyTextColor = Color(0xFF666666);
  static const String _inShortLabelFallback = 'In Short';

  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _sectionKeys = {
    for (var i = 1; i <= 12; i++) i: GlobalKey(),
  };

  /// Cached translations — resolved once per page open (avoids lag while scrolling).
  late final Map<String, String> _t;
  bool _stringsReady = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_stringsReady) {
      _t = _loadAllStrings();
      _stringsReady = true;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String _tr(String key, String fallback) {
    final value = _t[key];
    if (value == null || value.isEmpty || value == key) {
      return fallback;
    }
    return value;
  }

  Future<void> _scrollToSection(int section) async {
    if (!_scrollController.hasClients) return;

    final listIndex = section + 2;
    const blockHeights = <double>[720, 900, 520];
    var offset = 0.0;
    for (var i = 0; i < listIndex && i < blockHeights.length; i++) {
      offset += blockHeights[i];
    }
    if (listIndex >= blockHeights.length) {
      offset += (listIndex - blockHeights.length) * 560;
    }

    final maxScroll = _scrollController.position.maxScrollExtent;
    await _scrollController.animateTo(
      offset.clamp(0.0, maxScroll),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );

    for (var attempt = 0; attempt < 8; attempt++) {
      if (!mounted) return;
      await Future<void>.delayed(Duration(milliseconds: attempt == 0 ? 80 : 40));
      if (!mounted) return;

      final targetContext = _sectionKeys[section]?.currentContext;
      if (targetContext != null) {
        await Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
          alignment: 0.05,
        );
        return;
      }

      final nudge = (_scrollController.offset + 120).clamp(0.0, maxScroll);
      if (nudge != _scrollController.offset) {
        _scrollController.jumpTo(nudge);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_stringsReady) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: _goldColor)),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: _goldColor,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _tr('privacy.app_bar', 'Privacy Policy'),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.all(20),
        children: [
          RepaintBoundary(child: _buildIntroBlock()),
          RepaintBoundary(child: _buildSummaryBlock()),
          RepaintBoundary(child: _buildTocBlock()),
          for (var section = 1; section <= 12; section++)
            RepaintBoundary(child: _buildSectionBlock(section)),
        ],
      ),
    );
  }

  Widget _sectionAnchor(int section, Widget child) {
    return KeyedSubtree(
      key: _sectionKeys[section],
      child: child,
    );
  }

  Widget _buildIntroBlock() {
    return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
          _tr('privacy.main_title', 'PRIVACY POLICY'),
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            color: Colors.black,
          ),
            ),
            const SizedBox(height: 8),
            Text(
          _tr('privacy.last_updated', 'Last updated May 19, 2026'),
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey[600],
            fontStyle: FontStyle.italic,
          ),
            ),
            const Divider(height: 40, thickness: 1.5),
            Text(
          _tr('privacy.intro_text', ''),
          style: const TextStyle(fontSize: 15, height: 1.6, color: _bodyTextColor),
        ),
        _bullet(_tr('privacy.intro_bullet1', '')),
        _bullet(_tr('privacy.intro_bullet2', '')),
        _bullet(_tr('privacy.intro_bullet3', '')),
            const SizedBox(height: 20),
        _bold(_tr('privacy.qs_title', 'Questions or concerns?')),
            Text(
          _tr('privacy.qs_body', ''),
          style: const TextStyle(fontSize: 15, color: _bodyTextColor, height: 1.5),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildSummaryBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(_tr('privacy.summary_title', 'SUMMARY OF KEY POINTS')),
            Text(
          _tr('privacy.summary_intro', ''),
          style: const TextStyle(fontSize: 15, color: _bodyTextColor),
        ),
        _summary(
          _tr('privacy.sum_q1', ''),
          _tr('privacy.sum_a1', ''),
        ),
        _summary(
          _tr('privacy.sum_q2', ''),
          _tr('privacy.sum_a2', ''),
        ),
        _summary(
          _tr('privacy.sum_q3', ''),
          _tr('privacy.sum_a3', ''),
        ),
        _summary(
          _tr('privacy.sum_q4', ''),
          _tr('privacy.sum_a4', ''),
        ),
        _summary(
          _tr('privacy.sum_q5', ''),
          _tr('privacy.sum_a5', ''),
        ),
        _summary(
          _tr('privacy.sum_q6', ''),
          _tr('privacy.sum_a6', ''),
        ),
        _summary(
          _tr('privacy.sum_q7', ''),
          _tr('privacy.sum_a7', ''),
        ),
        _summary(
          _tr('privacy.sum_q8', ''),
          _tr('privacy.sum_a8', ''),
        ),
        _summary(
          _tr('privacy.sum_q9', ''),
          _tr('privacy.sum_a9', ''),
        ),
        _summary(
          _tr('privacy.sum_q10', ''),
          _tr('privacy.sum_a10', ''),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildTocBlock() {
    final items = <(int, String)>[
      (1, _tr('privacy.toc_1', '')),
      (2, _tr('privacy.toc_2', '')),
      (3, _tr('privacy.toc_3', '')),
      (4, _tr('privacy.toc_4', '')),
      (5, _tr('privacy.toc_5', '')),
      (6, _tr('privacy.toc_6', '')),
      (7, _tr('privacy.toc_7', '')),
      (8, _tr('privacy.toc_8', '')),
      (9, _tr('privacy.toc_9', '')),
      (10, _tr('privacy.toc_10', '')),
      (11, _tr('privacy.toc_11', '')),
      (12, _tr('privacy.toc_12', '')),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(_tr('privacy.toc_title', 'TABLE OF CONTENTS')),
        ...items.map(
          (e) => _tocItem(e.$1, e.$2),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildSectionBlock(int section) {
    return switch (section) {
      1 => _buildSection1(),
      2 => _buildSection2(),
      3 => _buildSection3(),
      4 => _buildSection4(),
      5 => _buildSection5(),
      6 => _buildSection6(),
      7 => _buildSection7(),
      8 => _buildSection8(),
      9 => _buildSection9(),
      10 => _buildSection10(),
      11 => _buildSection11(),
      12 => _buildSection12(),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _buildSection1() {
    return _sectionAnchor(
      1,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s1_title', '')),
          _bold(_tr('privacy.s1_sub1', '')),
          _inShort(_tr('privacy.s1_short1', '')),
          _body(_tr('privacy.s1_body1', '')),
            const SizedBox(height: 10),
          _bold(_tr('privacy.s1_sub2', '')),
          _body(_tr('privacy.s1_body2', '')),
          _bullet(_tr('privacy.s1_item1', '')),
          _bullet(_tr('privacy.s1_item2', '')),
            const SizedBox(height: 15),
          _bold(_tr('privacy.s1_sub3', '')),
          _body(_tr('privacy.s1_body3', '')),
          _bullet(_tr('privacy.s1_item3', '')),
            const SizedBox(height: 15),
          _bold(_tr('privacy.s1_sub4', '')),
          _body(_tr('privacy.s1_body4', '')),
          _bullet(_tr('privacy.s1_item4', '')),
          _bullet(_tr('privacy.s1_item5', '')),
          _bullet(_tr('privacy.s1_item6', '')),
          _body(_tr('privacy.s1_body5', '')),
          _body(_tr('privacy.s1_body6', '')),
            const SizedBox(height: 15),
          _bold(_tr('privacy.s1_sub5', '')),
          _inShort(_tr('privacy.s1_short2', '')),
          _body(_tr('privacy.s1_body7', '')),
          _body(_tr('privacy.s1_body8', '')),
          _bullet(_tr('privacy.s1_item7', '')),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection2() {
    return _sectionAnchor(
      2,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s2_title', '')),
          _inShort(_tr('privacy.s2_short', '')),
          _body(_tr('privacy.s2_body1', '')),
          _bullet(_tr('privacy.s2_item1', '')),
          _bullet(_tr('privacy.s2_item2', '')),
          _bullet(_tr('privacy.s2_item3', '')),
          _bullet(_tr('privacy.s2_item4', '')),
          _bullet(_tr('privacy.s2_item5', '')),
          _bullet(_tr('privacy.s2_item6', '')),
          _bullet(_tr('privacy.s2_item7', '')),
          _bullet(_tr('privacy.s2_item8', '')),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection3() {
    return _sectionAnchor(
      3,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s3_title', '')),
          _inShort(_tr('privacy.s3_short', '')),
          _bold(_tr('privacy.s3_sub1', '')),
          _body(_tr('privacy.s3_body1', '')),
          _body(_tr('privacy.s3_body2', '')),
          _bullet(_tr('privacy.s3_item1', '')),
          _bullet(_tr('privacy.s3_item2', '')),
          _bullet(_tr('privacy.s3_item3', '')),
          _bullet(_tr('privacy.s3_item4', '')),
          _bullet(_tr('privacy.s3_item5', '')),
          _bullet(_tr('privacy.s3_item6', '')),
          _bullet(_tr('privacy.s3_item8', '')),
          _body(_tr('privacy.s3_body3', '')),
          _bullet(_tr('privacy.s3_item7', '')),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection4() {
    return _sectionAnchor(
      4,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s4_title', '')),
          _inShort(_tr('privacy.s4_short', '')),
          _body(_tr('privacy.s4_body1', '')),
          _body(_tr('privacy.s4_body2', '')),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection5() {
    return _sectionAnchor(
      5,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s5_title', '')),
          _inShort(_tr('privacy.s5_short', '')),
          _body(_tr('privacy.s5_body1', '')),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection6() {
    return _sectionAnchor(
      6,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s6_title', '')),
          _inShort(_tr('privacy.s6_short', '')),
          _bold(_tr('privacy.s6_sub1', '')),
          _body(_tr('privacy.s6_body1', '')),
          _body(_tr('privacy.s6_body2', '')),
            const SizedBox(height: 15),
          _bold(_tr('privacy.s6_sub2', '')),
          _body(_tr('privacy.s6_body3', '')),
          _bullet(_tr('privacy.s6_item1', '')),
          _bullet(_tr('privacy.s6_item2', '')),
          _body(_tr('privacy.s6_body4', '')),
          _body(_tr('privacy.s6_body5', '')),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection7() {
    return _sectionAnchor(
      7,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s7_title', '')),
          _body(_tr('privacy.s7_body1', '')),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection8() {
    return _sectionAnchor(
      8,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s8_title', '')),
          _inShort(_tr('privacy.s8_short', '')),
          _body(_tr('privacy.s8_body1', '')),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection9() {
    return _sectionAnchor(
      9,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s9_title', '')),
          _body(_tr('privacy.s9_body1', '')),
            const SizedBox(height: 15),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Text(
                  _tr('privacy.s9_address1', 'OramaDev'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(_tr('privacy.s9_address2', '')),
                Text(_tr('privacy.s9_address3', '')),
                Text(_tr('privacy.s9_address4', '')),
                Text(_tr('privacy.s9_address5', '')),
                ],
              ),
            ),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection10() {
    return _sectionAnchor(
      10,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s10_title', '')),
          _body(_tr('privacy.s10_body1', '')),
            const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection11() {
    return _sectionAnchor(
      11,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s11_title', '')),
          _inShort(_tr('privacy.s11_short', '')),
          _bold(_tr('privacy.s11_sub1', '')),
          _body(_tr('privacy.s11_body1', '')),
          _bullet(_tr('privacy.s11_item1', '')),
          _bullet(_tr('privacy.s11_item2', '')),
          _bullet(_tr('privacy.s11_item3', '')),
          _bullet(_tr('privacy.s11_item4', '')),
          _bullet(_tr('privacy.s11_item5', '')),
          _bullet(_tr('privacy.s11_item6', '')),
          _bullet(_tr('privacy.s11_item7', '')),
            const SizedBox(height: 15),
          _bold(_tr('privacy.s11_sub2', '')),
          _body(_tr('privacy.s11_body2', '')),
          _bullet(_tr('privacy.s11_item8', '')),
          _bullet(_tr('privacy.s11_item9', '')),
          _bullet(_tr('privacy.s11_item10', '')),
          _bullet(_tr('privacy.s11_item11', '')),
            const SizedBox(height: 15),
          _bold(_tr('privacy.s11_sub3', '')),
          _body(_tr('privacy.s11_body3', '')),
          _bullet(_tr('privacy.s11_item12', '')),
          _bullet(_tr('privacy.s11_item13', '')),
          _bullet(_tr('privacy.s11_item14', '')),
          _bullet(_tr('privacy.s11_item15', '')),
            const SizedBox(height: 15),
          _bold(_tr('privacy.s11_sub4', '')),
          _body(_tr('privacy.s11_body4', '')),
          _bullet(_tr('privacy.s11_item16', '')),
          _bullet(_tr('privacy.s11_item17', '')),
          _bullet(_tr('privacy.s11_item18', '')),
          _body(_tr('privacy.s11_body5', '')),
            const SizedBox(height: 15),
          _bold(_tr('privacy.s11_sub5', '')),
          _body(_tr('privacy.s11_body6', '')),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildSection12() {
    return _sectionAnchor(
      12,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(_tr('privacy.s12_title', '')),
          _inShort(_tr('privacy.s12_short', '')),
          _body(_tr('privacy.s12_body1', '')),
          const SizedBox(height: 12),
          _bold(_tr('privacy.s12_sub1', '')),
          _bullet(_tr('privacy.s12_item1', '')),
          _bullet(_tr('privacy.s12_item2', '')),
          const SizedBox(height: 12),
          _bold(_tr('privacy.s12_sub2', '')),
          _bullet(_tr('privacy.s12_item3', '')),
          _bullet(_tr('privacy.s12_item4', '')),
          _bullet(_tr('privacy.s12_item5', '')),
          const SizedBox(height: 12),
          _bold(_tr('privacy.s12_sub3', '')),
          _bullet(_tr('privacy.s12_item6', '')),
          _bullet(_tr('privacy.s12_item7', '')),
          const SizedBox(height: 12),
          _bold(_tr('privacy.s12_sub4', '')),
          _bullet(_tr('privacy.s12_item8', '')),
          _bullet(_tr('privacy.s12_item9', '')),
          const SizedBox(height: 12),
          _bold(_tr('privacy.s12_sub5', '')),
          _bullet(_tr('privacy.s12_item10', '')),
          _bullet(_tr('privacy.s12_item11', '')),
          const SizedBox(height: 12),
          _bold(_tr('privacy.s12_sub6', '')),
          _bullet(_tr('privacy.s12_item12', '')),
          _bullet(_tr('privacy.s12_item13', '')),
          _bullet(_tr('privacy.s12_item14', '')),
            const SizedBox(height: 50),
          ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.black,
        ),
      ),
    );
  }

  Widget _bold(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 16,
          color: Colors.black,
        ),
      ),
    );
  }

  Widget _body(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 15, color: _bodyTextColor, height: 1.5),
      ),
    );
  }

  Widget _inShort(String text) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blueGrey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.blueGrey.shade100),
      ),
      child: Text(
        '${_tr('privacy.in_short_label', _inShortLabelFallback)}: $text',
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: Colors.blueGrey.shade800,
        ),
      ),
    );
  }

  Widget _bullet(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 10, top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Text(
              '• ',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 15,
                color: _bodyTextColor,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(String q, String a) {
    return Padding(
      padding: const EdgeInsets.only(top: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            q,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.black,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            a,
            style: const TextStyle(
              color: _bodyTextColor,
              fontSize: 14,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tocItem(int section, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _scrollToSection(section),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(
              children: [
                Text(
                  '$section.',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade700,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
      child: Text(
                    label,
                    style: TextStyle(
                      color: Colors.blue.shade700,
          fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios,
                  size: 12,
                  color: Colors.blue.shade400,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _resolveTr(String key) {
    try {
      final translation = key.tr();
      if (translation == key || translation.isEmpty) {
        return '';
      }
      return translation;
    } catch (_) {
      return '';
    }
  }

  static Map<String, String> _loadAllStrings() {
    const keys = [
      'privacy.app_bar',
      'privacy.main_title',
      'privacy.last_updated',
      'privacy.intro_text',
      'privacy.intro_bullet1',
      'privacy.intro_bullet2',
      'privacy.intro_bullet3',
      'privacy.qs_title',
      'privacy.qs_body',
      'privacy.summary_title',
      'privacy.summary_intro',
      'privacy.sum_q1',
      'privacy.sum_a1',
      'privacy.sum_q2',
      'privacy.sum_a2',
      'privacy.sum_q3',
      'privacy.sum_a3',
      'privacy.sum_q4',
      'privacy.sum_a4',
      'privacy.sum_q5',
      'privacy.sum_a5',
      'privacy.sum_q6',
      'privacy.sum_a6',
      'privacy.sum_q7',
      'privacy.sum_a7',
      'privacy.sum_q8',
      'privacy.sum_a8',
      'privacy.sum_q9',
      'privacy.sum_a9',
      'privacy.sum_q10',
      'privacy.sum_a10',
      'privacy.toc_title',
      'privacy.toc_1',
      'privacy.toc_2',
      'privacy.toc_3',
      'privacy.toc_4',
      'privacy.toc_5',
      'privacy.toc_6',
      'privacy.toc_7',
      'privacy.toc_8',
      'privacy.toc_9',
      'privacy.toc_10',
      'privacy.toc_11',
      'privacy.toc_12',
      'privacy.in_short_label',
      'privacy.s1_title',
      'privacy.s1_sub1',
      'privacy.s1_short1',
      'privacy.s1_body1',
      'privacy.s1_sub2',
      'privacy.s1_body2',
      'privacy.s1_item1',
      'privacy.s1_item2',
      'privacy.s1_sub3',
      'privacy.s1_body3',
      'privacy.s1_item3',
      'privacy.s1_sub4',
      'privacy.s1_body4',
      'privacy.s1_item4',
      'privacy.s1_item5',
      'privacy.s1_item6',
      'privacy.s1_body5',
      'privacy.s1_body6',
      'privacy.s1_sub5',
      'privacy.s1_short2',
      'privacy.s1_body7',
      'privacy.s1_body8',
      'privacy.s1_item7',
      'privacy.s2_title',
      'privacy.s2_short',
      'privacy.s2_body1',
      'privacy.s2_item1',
      'privacy.s2_item2',
      'privacy.s2_item3',
      'privacy.s2_item4',
      'privacy.s2_item5',
      'privacy.s2_item6',
      'privacy.s2_item7',
      'privacy.s2_item8',
      'privacy.s3_title',
      'privacy.s3_short',
      'privacy.s3_sub1',
      'privacy.s3_body1',
      'privacy.s3_body2',
      'privacy.s3_item1',
      'privacy.s3_item2',
      'privacy.s3_item3',
      'privacy.s3_item4',
      'privacy.s3_item5',
      'privacy.s3_item6',
      'privacy.s3_item8',
      'privacy.s3_body3',
      'privacy.s3_item7',
      'privacy.s4_title',
      'privacy.s4_short',
      'privacy.s4_body1',
      'privacy.s4_body2',
      'privacy.s5_title',
      'privacy.s5_short',
      'privacy.s5_body1',
      'privacy.s6_title',
      'privacy.s6_short',
      'privacy.s6_sub1',
      'privacy.s6_body1',
      'privacy.s6_body2',
      'privacy.s6_sub2',
      'privacy.s6_body3',
      'privacy.s6_item1',
      'privacy.s6_item2',
      'privacy.s6_body4',
      'privacy.s6_body5',
      'privacy.s7_title',
      'privacy.s7_body1',
      'privacy.s8_title',
      'privacy.s8_short',
      'privacy.s8_body1',
      'privacy.s9_title',
      'privacy.s9_body1',
      'privacy.s9_address1',
      'privacy.s9_address2',
      'privacy.s9_address3',
      'privacy.s9_address4',
      'privacy.s9_address5',
      'privacy.s10_title',
      'privacy.s10_body1',
      'privacy.s11_title',
      'privacy.s11_short',
      'privacy.s11_sub1',
      'privacy.s11_body1',
      'privacy.s11_item1',
      'privacy.s11_item2',
      'privacy.s11_item3',
      'privacy.s11_item4',
      'privacy.s11_item5',
      'privacy.s11_item6',
      'privacy.s11_item7',
      'privacy.s11_sub2',
      'privacy.s11_body2',
      'privacy.s11_item8',
      'privacy.s11_item9',
      'privacy.s11_item10',
      'privacy.s11_item11',
      'privacy.s11_sub3',
      'privacy.s11_body3',
      'privacy.s11_item12',
      'privacy.s11_item13',
      'privacy.s11_item14',
      'privacy.s11_item15',
      'privacy.s11_sub4',
      'privacy.s11_body4',
      'privacy.s11_item16',
      'privacy.s11_item17',
      'privacy.s11_item18',
      'privacy.s11_body5',
      'privacy.s11_sub5',
      'privacy.s11_body6',
      'privacy.s12_title',
      'privacy.s12_short',
      'privacy.s12_body1',
      'privacy.s12_sub1',
      'privacy.s12_item1',
      'privacy.s12_item2',
      'privacy.s12_sub2',
      'privacy.s12_item3',
      'privacy.s12_item4',
      'privacy.s12_item5',
      'privacy.s12_sub3',
      'privacy.s12_item6',
      'privacy.s12_item7',
      'privacy.s12_sub4',
      'privacy.s12_item8',
      'privacy.s12_item9',
      'privacy.s12_sub5',
      'privacy.s12_item10',
      'privacy.s12_item11',
      'privacy.s12_sub6',
      'privacy.s12_item12',
      'privacy.s12_item13',
      'privacy.s12_item14',
    ];

    return {for (final key in keys) key: _resolveTr(key)};
  }
}
