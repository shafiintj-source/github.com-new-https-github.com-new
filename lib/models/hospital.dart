import 'dart:math';

enum HospitalSource { govtOffline, osmLive, googlePlaces }

class Hospital {
  final String id;
  final String name;
  final String address;
  final String phone;
  final double latitude;
  final double longitude;
  final String category; // e.g., Emergency, Eye, Skin, Ortho, Dental, Cardio, Child, ENT, General
  final bool isEmergency;
  final bool isGovt;
  final HospitalSource source;
  final double? distanceKm;

  const Hospital({
    required this.id,
    required this.name,
    required this.address,
    required this.phone,
    required this.latitude,
    required this.longitude,
    required this.category,
    this.isEmergency = false,
    this.isGovt = false,
    required this.source,
    this.distanceKm,
  });

  Hospital copyWith({double? distanceKm}) {
    return Hospital(
      id: id,
      name: name,
      address: address,
      phone: phone,
      latitude: latitude,
      longitude: longitude,
      category: category,
      isEmergency: isEmergency,
      isGovt: isGovt,
      source: source,
      distanceKm: distanceKm ?? this.distanceKm,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'phone': phone,
        'latitude': latitude,
        'longitude': longitude,
        'category': category,
        'isEmergency': isEmergency,
        'isGovt': isGovt,
        'source': source.name,
      };

  factory Hospital.fromJson(Map<String, dynamic> json) {
    return Hospital(
      id: json['id'] ?? '',
      name: json['name'] ?? 'Hospital',
      address: json['address'] ?? '',
      phone: json['phone'] ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      category: json['category'] ?? 'General',
      isEmergency: json['isEmergency'] ?? false,
      isGovt: json['isGovt'] ?? false,
      source: HospitalSource.values.firstWhere(
        (e) => e.name == json['source'],
        orElse: () => HospitalSource.osmLive,
      ),
    );
  }

  static double calculateDistanceKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double r = 6371.0;
    final double dLat = _deg2rad(lat2 - lat1);
    final double dLon = _deg2rad(lon2 - lon1);
    final double a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_deg2rad(lat1)) *
            cos(_deg2rad(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

  static double _deg2rad(double deg) => deg * (pi / 180.0);
}
