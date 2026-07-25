import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/providers/delivery_admin_providers/admin_providers.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';

// ─────────────────────────────────────────────
//  LIST PAGE  (search + compact rows)
// ─────────────────────────────────────────────
class BusinessOwnersOperationalFieldsPage extends ConsumerStatefulWidget {
  const BusinessOwnersOperationalFieldsPage({super.key});

  @override
  ConsumerState<BusinessOwnersOperationalFieldsPage> createState() =>
      _BusinessOwnersOperationalFieldsPageState();
}

class _BusinessOwnersOperationalFieldsPageState
    extends ConsumerState<BusinessOwnersOperationalFieldsPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ownersAsync = ref.watch(businessOwnersOperationalFieldsProvider);

    return ownersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 12),
            Text(
              'pending_delivery_men_page.unable_to_load'.tr(),
              style: const TextStyle(
                  color: Colors.red, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () =>
                  ref.invalidate(businessOwnersOperationalFieldsProvider),
              child: Text('common.try_again'.tr()),
            ),
          ],
        ),
      ),
      data: (owners) {
        // Filter by search query
        final filtered = _query.isEmpty
            ? owners
            : owners
                .where((o) => (o['business_name']?.toString() ?? '')
                    .toLowerCase()
                    .contains(_query.toLowerCase()))
                .toList();

        return RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(businessOwnersOperationalFieldsProvider),
          child: Column(
            children: [
              // ── Search bar ──
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'business_owners_page.search_hint'.tr(),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceVariant,
                  ),
                ),
              ),
              // ── List ──
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          _query.isEmpty
                              ? 'business_owners_page.no_owners'.tr()
                              : 'business_owners_page.no_results'
                                  .tr(namedArgs: {'query': _query}),
                          style: const TextStyle(
                              color: Colors.grey, fontSize: 16),
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final owner = filtered[index];
                          return _OwnerListTile(owner: owner);
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────
//  COMPACT TILE  (tap → detail page)
// ─────────────────────────────────────────────
class _OwnerListTile extends StatelessWidget {
  final Map<String, dynamic> owner;

  const _OwnerListTile({required this.owner});

  @override
  Widget build(BuildContext context) {
    final bool isActive =
        owner['is_active'] == true || owner['is_active'] == 1;
    final bool isAvailable =
        owner['is_available'] == true || owner['is_available'] == 1;
    final String opening = owner['opening_time']?.toString() ?? '--:--';
    final String closing = owner['closing_time']?.toString() ?? '--:--';
    final String name =
        owner['business_name']?.toString() ?? 'Unknown';

    return Card(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 1.5,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BusinessOwnerDetailPage(owner: owner),
          ),
        ),
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // Avatar
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: CustomNetworkImage(
                  imageUrl: owner['cover_image']?.toString(),
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                  placeholder: 'store',
                ),
              ),
              const SizedBox(width: 12),
              // Name + hours
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$opening  –  $closing',
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              // Status badges
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _StatusChip(
                      label: 'business_owners_page.active'.tr(),
                      active: isActive,
                      color: Colors.green),
                  const SizedBox(height: 4),
                  _StatusChip(
                      label: 'business_owners_page.available'.tr(),
                      active: isAvailable,
                      color: Colors.blue),
                ],
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;

  const _StatusChip(
      {required this.label, required this.active, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (active ? color : Colors.grey).withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: active ? color : Colors.grey,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  DETAIL PAGE  (full edit controls)
// ─────────────────────────────────────────────
class BusinessOwnerDetailPage extends ConsumerStatefulWidget {
  final Map<String, dynamic> owner;

  const BusinessOwnerDetailPage({super.key, required this.owner});

  @override
  ConsumerState<BusinessOwnerDetailPage> createState() =>
      _BusinessOwnerDetailPageState();
}

class _BusinessOwnerDetailPageState
    extends ConsumerState<BusinessOwnerDetailPage> {
  late Map<String, dynamic> _owner;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _owner = Map<String, dynamic>.from(widget.owner);
  }

  Future<void> _updateField(Map<String, dynamic> fields) async {
    if (_isUpdating) return;
    setState(() => _isUpdating = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      final result = await repo.updateBusinessOwnerOperationalFields(
        _owner['id'] as int,
        fields,
      );

      if (result['success'] == true) {
        // Merge returned data into local state so UI refreshes instantly
        final updated = result['data'] as Map<String, dynamic>?;
        if (updated != null && mounted) {
          setState(() => _owner = {..._owner, ...updated});
        }
        ref.invalidate(businessOwnersOperationalFieldsProvider);
      } else if (mounted) {
        final errorKey =
            result['error_key']?.toString() ?? 'error.unknown';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorKey.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error.unknown'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _pickTime(String field, String currentValue) async {
    final parts = currentValue.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '9') ?? 9,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
    final picked =
        await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      await _updateField({field: formatted});
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isActive =
        _owner['is_active'] == true || _owner['is_active'] == 1;
    final bool isAvailable =
        _owner['is_available'] == true || _owner['is_available'] == 1;
    final bool needsResponsibility =
        _owner['requires_responsibility_verification'] == true ||
        _owner['requires_responsibility_verification'] == 1 ||
        _owner['requires_age_verification'] == true ||
        _owner['requires_age_verification'] == 1;
    final String openingTime = _owner['opening_time']?.toString() ?? '--:--';
    final String closingTime = _owner['closing_time']?.toString() ?? '--:--';
    final String name =
        _owner['business_name']?.toString() ?? 'Unknown';

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppChrome.bar(
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: AbsorbPointer(
        absorbing: _isUpdating,
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Cover / Hero ──
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: CustomNetworkImage(
                        imageUrl: _owner['cover_image']?.toString(),
                        width: double.infinity,
                        height: 160,
                        fit: BoxFit.cover,
                        placeholder: 'store',
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ── Business Hours section ──
                  _SectionHeader(
                      label: 'business_owners_page.business_hours'.tr(),
                      icon: Icons.schedule),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _TimeButton(
                          label: 'business_owners_page.opening_time'.tr(),
                          time: openingTime,
                          icon: Icons.wb_sunny_outlined,
                          color: AppColors.primary,
                          onTap: () =>
                              _pickTime('opening_time', openingTime),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _TimeButton(
                          label: 'business_owners_page.closing_time'.tr(),
                          time: closingTime,
                          icon: Icons.nights_stay_outlined,
                          color: Colors.indigo,
                          onTap: () =>
                              _pickTime('closing_time', closingTime),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ── Status section ──
                  _SectionHeader(
                      label: 'business_owners_page.status'.tr(),
                      icon: Icons.toggle_on_outlined),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _ToggleRow(
                          label: 'business_owners_page.active'.tr(),
                          value: isActive,
                          activeColor: Colors.green,
                          onChanged: (val) =>
                              _updateField({'is_active': val}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ToggleRow(
                          label: 'business_owners_page.available'.tr(),
                          value: isAvailable,
                          activeColor: Colors.blue,
                          onChanged: (val) =>
                              _updateField({'is_available': val}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ToggleRow(
                    label: 'business_owners_page.responsibility_verification'
                        .tr(),
                    value: needsResponsibility,
                    activeColor: Colors.deepOrange,
                    onChanged: (val) => _updateField({
                      'requires_responsibility_verification': val,
                    }),
                  ),
                ],
              ),
            ),
            // Loading overlay
            if (_isUpdating)
              Container(
                color: Colors.black.withOpacity(0.15),
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}

// Small section header
class _SectionHeader extends StatelessWidget {
  final String label;
  final IconData icon;

  const _SectionHeader({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ],
    );
  }
}

class _TimeButton extends StatelessWidget {
  final String label;
  final String time;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const _TimeButton({
    required this.label,
    required this.time,
    required this.icon,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(fontSize: 11, color: color),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  Text(time,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: color)),
                ],
              ),
            ),
            Icon(Icons.edit, size: 14, color: color.withOpacity(0.6)),
          ],
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final String label;
  final bool value;
  final Color activeColor;
  final ValueChanged<bool>? onChanged;

  const _ToggleRow({
    required this.label,
    required this.value,
    required this.activeColor,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: (value ? activeColor : Colors.grey).withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: (value ? activeColor : Colors.grey).withOpacity(0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(label,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: value ? activeColor : Colors.grey),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          Transform.scale(
            scale: 0.85,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeColor: activeColor,
            ),
          ),
        ],
      ),
    );
  }
}
