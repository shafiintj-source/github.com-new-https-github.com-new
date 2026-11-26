import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../data/offline_hospitals.dart';
import '../models/hospital.dart';

class HospitalService {
  // Optional: Add your Google Places API key here if you want to enable Layer 3.
  // Keeping it empty uses Layer 1 (Offline Govt) + Layer 2 (Free OpenStreetMap Overpass API) at ₹0 cost.
  static const String googlePlacesApiKey = '';

  static const Duration _cacheDuration = Duration(hours: 24);

  Future<List<Hospital>> findNearbyHospitals({
    required double lat,
    required double lng,
    String department = 'All',
    String searchQuery = '',
    int radiusMeters = 15000,
  }) async {
    final String cacheKey =
        'cache_${lat.toStringAsFixed(2)}_${lng.toStringAsFixed(2)}_$department';

    List<Hospital> results = [];

    if (searchQuery.trim().isEmpty) {
      final cached = await _getFromCache(cacheKey);
      if (cached != null && cached.isNotEmpty) {
        results = cached;
      }
    }

    if (results.isEmpty) {
      try {
        results = await _fetchFromOverpass(
          lat: lat,
          lng: lng,
          radiusMeters: radiusMeters,
        );
      } catch (_) {}

      if (results.length < 5 && googlePlacesApiKey.isNotEmpty) {
        try {
          final googleResults = await _fetchFromGooglePlaces(
            lat: lat,
            lng: lng,
            radiusMeters: radiusMeters.toDouble(),
            department: department,
            searchQuery: searchQuery,
          );
          results = _mergeUnique(results, googleResults);
        } catch (_) {}
      }

      if (searchQuery.trim().isEmpty && results.isNotEmpty) {
        await _saveToCache(cacheKey, results);
      }
    }

    final offlineList = await loadOfflineIndiaHospitals();
    final govtMatches = offlineList.where((h) {
      final dist = Hospital.calculateDistanceKm(lat, lng, h.latitude, h.longitude);
      if (searchQuery.trim().isNotEmpty) {
        final q = searchQuery.toLowerCase();
        return h.name.toLowerCase().contains(q) ||
            h.address.toLowerCase().contains(q);
      }
      return dist <= 100.0;
    }).toList();

    final merged = _mergeUnique(results, govtMatches);

    final withDistances = merged
        .map((h) => h.copyWith(
              distanceKm:
                  Hospital.calculateDistanceKm(lat, lng, h.latitude, h.longitude),
            ))
        .where((h) => _matchesDepartment(h, department))
        .where((h) => _matchesSearch(h, searchQuery))
        .toList();

    withDistances.sort(
      (a, b) => (a.distanceKm ?? 9999).compareTo(b.distanceKm ?? 9999),
    );
    return withDistances;
  }

  Future<({double lat, double lng, String displayName})?> geocodePlace(
      String query) async {
    if (query.trim().isEmpty) return null;
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': '$query, India',
      'format': 'json',
      'limit': '1',
    });
    final res = await http.get(uri, headers: {
      'User-Agent': 'CareNearIndia/1.0 (contact@carenear.app)',
    }).timeout(const Duration(seconds: 8));

    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List;
      if (list.isNotEmpty) {
        final item = list.first;
        return (
          lat: double.parse(item['lat'].toString()),
          lng: double.parse(item['lon'].toString()),
          displayName: item['display_name'].toString(),
        );
      }
    }
    return null;
  }

  Future<List<Hospital>> _fetchFromOverpass({
    required double lat,
    required double lng,
    required int radiusMeters,
  }) async {
    final String query = '''
[out:json][timeout:20];
(
  node["amenity"~"hospital|clinic|doctors|dentist"](around:$radiusMeters,$lat,$lng);
  way["amenity"~"hospital|clinic|doctors|dentist"](around:$radiusMeters,$lat,$lng);
  node["healthcare"~"hospital|clinic|doctor|centre|optometrist"](around:$radiusMeters,$lat,$lng);
  way["healthcare"~"hospital|clinic|doctor|centre|optometrist"](around:$radiusMeters,$lat,$lng);
);
out center 200;
''';

    final res = await http
        .post(
          Uri.parse('https://overpass-api.de/api/interpreter'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'data': query},
        )
        .timeout(const Duration(seconds: 20));

    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final elements = (data['elements'] as List?) ?? [];

    final List<Hospital> hospitals = [];
    for (final el in elements) {
      final tags = (el['tags'] as Map<String, dynamic>?) ?? {};
      final name = tags['name']?.toString().trim();
      if (name == null || name.isEmpty) continue;

      final double? hLat = (el['lat'] ?? el['center']?['lat'])?.toDouble();
      final double? hLng = (el['lon'] ?? el['center']?['lon'])?.toDouble();
      if (hLat == null || hLng == null) continue;

      final specialty = _inferCategory(name, tags);
      final phone = (tags['phone'] ?? tags['contact:phone'] ?? '').toString();
      final addrParts = [
        tags['addr:street'],
        tags['addr:city'] ?? tags['addr:town'] ?? tags['addr:district'],
        tags['addr:postcode'],
      ].where((e) => e != null && e.toString().isNotEmpty).join(', ');

      final bool isEmerg = tags['emergency'] == 'yes' ||
          specialty == 'Emergency' ||
          name.toLowerCase().contains('medical college') ||
          name.toLowerCase().contains('trauma');

      final bool isGovt = (tags['operator:type'] == 'government') ||
          (tags['ownership'] == 'public') ||
          name.toLowerCase().contains('govt') ||
          name.toLowerCase().contains('government') ||
          name.toLowerCase().contains('taluk') ||
          name.toLowerCase().contains('district hospital') ||
          name.toLowerCase().contains('phc') ||
          name.toLowerCase().contains('chc');

      hospitals.add(Hospital(
        id: 'osm_${el['id']}',
        name: name,
        address: addrParts.isNotEmpty ? addrParts : 'Nearby Location',
        phone: phone,
        latitude: hLat,
        longitude: hLng,
        category: specialty,
        isEmergency: isEmerg,
        isGovt: isGovt,
        source: HospitalSource.osmLive,
      ));
    }
    return hospitals;
  }

  Future<List<Hospital>> _fetchFromGooglePlaces({
    required double lat,
    required double lng,
    required double radiusMeters,
    required String department,
    required String searchQuery,
  }) async {
    final String textQuery = searchQuery.trim().isNotEmpty
        ? '$searchQuery hospital clinic'
        : (department == 'All' ? 'hospital local clinic' : '$department hospital clinic');

    final uri = Uri.parse('https://places.googleapis.com/v1/places:searchText');
    final body = jsonEncode({
      'textQuery': textQuery,
      'locationBias': {
        'circle': {
          'center': {'latitude': lat, 'longitude': lng},
          'radius': radiusMeters,
        }
      },
      'maxResultCount': 20,
    });

    final res = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': googlePlacesApiKey,
        'X-Goog-FieldMask':
            'places.id,places.displayName,places.formattedAddress,places.location,places.types',
      },
      body: body,
    ).timeout(const Duration(seconds: 10));

    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final places = (data['places'] as List?) ?? [];

    return places.map((p) {
      final name = p['displayName']?['text']?.toString() ?? 'Hospital';
      final addr = p['formattedAddress']?.toString() ?? '';
      final loc = p['location'] ?? {};
      final pLat = (loc['latitude'] as num?)?.toDouble() ?? lat;
      final pLng = (loc['longitude'] as num?)?.toDouble() ?? lng;
      final cat = _inferCategory(name, {});
      return Hospital(
        id: 'gp_${p['id']}',
        name: name,
        address: addr,
        phone: '',
        latitude: pLat,
        longitude: pLng,
        category: cat,
        isEmergency: cat == 'Emergency',
        isGovt: name.toLowerCase().contains('govt') ||
            name.toLowerCase().contains('government'),
        source: HospitalSource.googlePlaces,
      );
    }).toList();
  }

  String _inferCategory(String name, Map<String, dynamic> tags) {
    final text =
        '${name.toLowerCase()} ${(tags['healthcare:speciality'] ?? '').toString().toLowerCase()} ${(tags['amenity'] ?? '').toString().toLowerCase()} ${(tags['healthcare'] ?? '').toString().toLowerCase()}';
    if (text.contains('eye') || text.contains('ophthal') || text.contains('vision') || text.contains('netra') || text.contains('optometr')) {
      return 'Eye';
    }
    if (text.contains('skin') || text.contains('derma') || text.contains('cosmet')) {
      return 'Skin';
    }
    if (text.contains('ortho') || text.contains('bone') || text.contains('spine')) {
      return 'Ortho';
    }
    if (text.contains('dental') || text.contains('dentist') || text.contains('tooth')) {
      return 'Dental';
    }
    if (text.contains('cardio') || text.contains('heart')) {
      return 'Cardiology';
    }
    if (text.contains('child') || text.contains('paediatr') || text.contains('pediatr') || text.contains('kids')) {
      return 'Child Care';
    }
    if (text.contains('ent') || text.contains('ear') || text.contains('nose')) {
      return 'ENT';
    }
    if (text.contains('clinic') || text.contains('polyclinic') || text.contains('doctors') || text.contains('dispensary')) {
      return 'Local Clinic';
    }
    if (text.contains('trauma') || text.contains('emergency') || text.contains('medical college') || text.contains('general hospital')) {
      return 'Emergency';
    }
    return 'General';
  }

  bool _matchesDepartment(Hospital h, String department) {
    if (department == 'All') return true;
    if (department == 'Govt') return h.isGovt;
    if (department == 'Local Clinic') {
      return h.category == 'Local Clinic' ||
          h.name.toLowerCase().contains('clinic') ||
          h.name.toLowerCase().contains('polyclinic');
    }
    if (department == 'Emergency') {
      return h.isEmergency || h.category == 'Emergency' || h.category == 'General';
    }
    return h.category.toLowerCase() == department.toLowerCase() ||
        h.name.toLowerCase().contains(department.toLowerCase());
  }

  bool _matchesSearch(Hospital h, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return h.name.toLowerCase().contains(q) ||
        h.address.toLowerCase().contains(q) ||
        h.category.toLowerCase().contains(q);
  }

  List<Hospital> _mergeUnique(List<Hospital> primary, List<Hospital> secondary) {
    final Map<String, Hospital> map = {};
    for (final h in [...primary, ...secondary]) {
      final key = h.name.toLowerCase().replaceAll(RegExp(r'\s+'), '');
      map.putIfAbsent(key, () => h);
    }
    return map.values.toList();
  }

  Future<List<Hospital>?> _getFromCache(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    final ts = prefs.getInt('${key}_ts');
    if (raw == null || ts == null) return null;
    final age = DateTime.now().millisecondsSinceEpoch - ts;
    if (age > _cacheDuration.inMilliseconds) return null;
    final list = jsonDecode(raw) as List;
    return list.map((e) => Hospital.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> _saveToCache(String key, List<Hospital> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(items.map((e) => e.toJson()).toList()));
    await prefs.setInt('${key}_ts', DateTime.now().millisecondsSinceEpoch);
  }
}
