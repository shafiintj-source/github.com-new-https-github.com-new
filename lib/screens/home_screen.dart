import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/offline_hospitals.dart';
import '../models/hospital.dart';
import '../services/hospital_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final HospitalService _service = HospitalService();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  double _currentLat = 10.0159;
  double _currentLng = 76.3419;
  String _locationLabel = 'Using GPS / Default Location';
  String _selectedDepartment = 'All';
  bool _loading = false;
  List<Hospital> _hospitals = [];

  @override
  void initState() {
    super.initState();
    _loadNearMe();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadNearMe() async {
    setState(() => _loading = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.always ||
            permission == LocationPermission.whileInUse) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 8),
            ),
          );
          _currentLat = pos.latitude;
          _currentLng = pos.longitude;
          _locationLabel =
              'Near You (${_currentLat.toStringAsFixed(3)}, ${_currentLng.toStringAsFixed(3)})';
        }
      }
    } catch (_) {
      _locationLabel = 'Offline / Default Location Mode';
    }
    await _fetchHospitals();
  }

  Future<void> _fetchHospitals({String query = ''}) async {
    setState(() => _loading = true);
    final list = await _service.findNearbyHospitals(
      lat: _currentLat,
      lng: _currentLng,
      department: _selectedDepartment,
      searchQuery: query,
    );
    if (!mounted) return;
    setState(() {
      _hospitals = list;
      _loading = false;
    });
  }

  Future<void> _handleSearchSubmit(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      await _fetchHospitals();
      return;
    }
    setState(() => _loading = true);
    final geo = await _service.geocodePlace(trimmed);
    if (geo != null) {
      _currentLat = geo.lat;
      _currentLng = geo.lng;
      _locationLabel = geo.displayName.split(',').take(2).join(', ');
      await _fetchHospitals();
    } else {
      await _fetchHospitals(query: trimmed);
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _fetchHospitals(query: value);
    });
  }

  Future<void> _callNumber(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openDirections(Hospital h) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${h.latitude},${h.longitude}',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A2540),
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('CareNear India', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(
              'Hospitals, Local Clinics & All Departments',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ActionChip(
              backgroundColor: Colors.red.shade600,
              side: BorderSide.none,
              label: const Text(
                'SOS 108',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              onPressed: () => _callNumber('108'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: const Color(0xFF0A2540),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Column(
              children: [
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kIndiaEmergencyHelplines.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final h = kIndiaEmergencyHelplines[i];
                      return ActionChip(
                        backgroundColor: Colors.red.shade700,
                        side: BorderSide.none,
                        avatar: const Icon(Icons.call, color: Colors.white, size: 15),
                        label: Text(
                          h.label,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                        onPressed: () => _callNumber(h.number),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  onSubmitted: _handleSearchSubmit,
                  decoration: InputDecoration(
                    hintText: 'Search city, local clinic, eye, skin, ortho...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _locationLabel,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 50,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: kDepartmentFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final dept = kDepartmentFilters[i];
                final selected = dept == _selectedDepartment;
                return ChoiceChip(
                  label: Text(dept),
                  selected: selected,
                  selectedColor: const Color(0xFF00897B),
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : Colors.black87,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  ),
                  onSelected: (_) {
                    setState(() => _selectedDepartment = dept);
                    _fetchHospitals(query: _searchCtrl.text);
                  },
                );
              },
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _hospitals.isEmpty
                    ? const Center(
                        child: Text(
                          'No hospitals or clinics found.\nTap "GPS Near Me" below or select "All".',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
                        itemCount: _hospitals.length,
                        itemBuilder: (_, i) => _buildHospitalCard(_hospitals[i]),
                      ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(32),
        color: const Color(0xFFE53935),
        child: InkWell(
          borderRadius: BorderRadius.circular(32),
          onTap: _loadNearMe,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.22),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.gps_fixed,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GPS Near Me',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '1-Tap Nearest Care',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHospitalCard(Hospital h) {
    final distText = h.distanceKm != null
        ? '${h.distanceKm!.toStringAsFixed(1)} km'
        : '-- km';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 1.5,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: h.isEmergency
                      ? Colors.red.shade50
                      : (h.category == 'Local Clinic'
                          ? Colors.amber.shade50
                          : Colors.teal.shade50),
                  child: Icon(
                    h.isEmergency
                        ? Icons.local_hospital
                        : Icons.medical_services,
                    color: h.isEmergency
                        ? Colors.red.shade700
                        : (h.category == 'Local Clinic'
                            ? Colors.amber.shade800
                            : Colors.teal.shade700),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        h.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        h.address,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A2540),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    distText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              children: [
                Chip(
                  label: Text(h.category, style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                ),
                if (h.isGovt)
                  Chip(
                    label: const Text('Govt', style: TextStyle(fontSize: 11)),
                    backgroundColor: Colors.green.shade50,
                    visualDensity: VisualDensity.compact,
                  ),
                if (h.isEmergency)
                  Chip(
                    label: const Text('24x7 / Emergency',
                        style: TextStyle(fontSize: 11)),
                    backgroundColor: Colors.red.shade50,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (h.phone.isNotEmpty)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _callNumber(h.phone),
                      icon: const Icon(Icons.call, size: 18),
                      label: const Text('Call'),
                    ),
                  ),
                if (h.phone.isNotEmpty) const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00897B),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _openDirections(h),
                    icon: const Icon(Icons.directions, size: 18),
                    label: const Text('Directions'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
