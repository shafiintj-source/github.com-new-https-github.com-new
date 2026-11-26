import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../models/hospital.dart';

class EmergencyHelpline {
  final String label;
  final String number;
  const EmergencyHelpline(this.label, this.number);
}

const List<EmergencyHelpline> kIndiaEmergencyHelplines = [
  EmergencyHelpline('108 Ambulance', '108'),
  EmergencyHelpline('112 National Emergency', '112'),
  EmergencyHelpline('102 Maternal/Child', '102'),
  EmergencyHelpline('104 Health Helpline', '104'),
];

const List<String> kDepartmentFilters = [
  'All',
  'Emergency',
  'Local Clinic',
  'Eye',
  'Skin',
  'Ortho',
  'Dental',
  'Cardiology',
  'Child Care',
  'ENT',
  'Govt',
];

List<Hospital>? _cachedOfflineAssetHospitals;

Future<List<Hospital>> loadOfflineIndiaHospitals() async {
  if (_cachedOfflineAssetHospitals != null) {
    return _cachedOfflineAssetHospitals!;
  }
  try {
    final raw = await rootBundle.loadString('assets/data/india_hospitals.json');
    final list = jsonDecode(raw) as List;
    _cachedOfflineAssetHospitals = list
        .map((e) => Hospital.fromJson(e as Map<String, dynamic>))
        .toList();
    return _cachedOfflineAssetHospitals!;
  } catch (_) {
    return [];
  }
}
