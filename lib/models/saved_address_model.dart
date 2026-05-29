import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'location_model.dart';

enum AddressType { home, work, gym, school, other }

class SavedAddressModel {
  final String id;
  final String label; // "Home", "Work", "My Gym", etc.
  final AddressType type;
  final LocationModel location;
  final String? apartmentFloor; // ✅ NEW
  final String? buildingName; // ✅ NEW
  final String? additionalNotes; // ✅ NEW
  final DateTime createdAt;
  final DateTime updatedAt;

  SavedAddressModel({
    String? id,
    required this.label,
    required this.type,
    required this.location,
    this.apartmentFloor,
    this.buildingName,
    this.additionalNotes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : id = id ?? const Uuid().v4(),
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  // Get icon for address type
  IconData get icon {
    switch (type) {
      case AddressType.home:
        return Icons.home_rounded;
      case AddressType.work:
        return Icons.work_rounded;
      case AddressType.gym:
        return Icons.fitness_center_rounded;
      case AddressType.school:
        return Icons.school_rounded;
      case AddressType.other:
        return Icons.location_on_rounded;
    }
  }

  // Get full address string
  String get fullAddress {
    final parts = <String>[];

    if (apartmentFloor != null && apartmentFloor!.isNotEmpty) {
      parts.add(apartmentFloor!);
    }
    if (buildingName != null && buildingName!.isNotEmpty) {
      parts.add(buildingName!);
    }
    parts.add(location.address);
    parts.add(location.city);

    return parts.join(', ');
  }

  // JSON serialization
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'type': type.toString().split('.').last,
    'location': location.toJson(),
    'apartmentFloor': apartmentFloor,
    'buildingName': buildingName,
    'additionalNotes': additionalNotes,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory SavedAddressModel.fromJson(Map<String, dynamic> json) {
    return SavedAddressModel(
      id: json['id'],
      label: json['label'],
      type: AddressType.values.firstWhere(
        (e) => e.toString().split('.').last == json['type'],
        orElse: () => AddressType.other,
      ),
      location: LocationModel.fromJson(json['location']),
      apartmentFloor: json['apartmentFloor'],
      buildingName: json['buildingName'],
      additionalNotes: json['additionalNotes'],
      createdAt: DateTime.parse(json['createdAt']),
      updatedAt: DateTime.parse(json['updatedAt']),
    );
  }

  SavedAddressModel copyWith({
    String? label,
    AddressType? type,
    LocationModel? location,
    String? apartmentFloor,
    String? buildingName,
    String? additionalNotes,
    DateTime? updatedAt,
  }) {
    return SavedAddressModel(
      id: id,
      label: label ?? this.label,
      type: type ?? this.type,
      location: location ?? this.location,
      apartmentFloor: apartmentFloor ?? this.apartmentFloor,
      buildingName: buildingName ?? this.buildingName,
      additionalNotes: additionalNotes ?? this.additionalNotes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  @override
  String toString() => label;
}
