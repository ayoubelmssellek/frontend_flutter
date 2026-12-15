class SupportLink {
  const SupportLink({
    required this.id,
    required this.platform,
    required this.title,
    required this.value,
    this.displayOrder = 0,
  });

  final int id;
  final String platform;
  final String title;
  final String value;
  final int displayOrder;

  factory SupportLink.fromJson(Map<String, dynamic> json) {
    return SupportLink(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      platform: (json['platform'] ?? 'custom').toString().trim().toLowerCase(),
      title: (json['title'] ?? '').toString().trim(),
      value: (json['value'] ?? '').toString().trim(),
      displayOrder:
          int.tryParse(json['display_order']?.toString() ?? '') ?? 0,
    );
  }
}
