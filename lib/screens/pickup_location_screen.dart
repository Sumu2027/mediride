import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class PickupLocationScreen extends StatefulWidget {
  const PickupLocationScreen({super.key});

  @override
  State<PickupLocationScreen> createState() => _PickupLocationScreenState();
}

class _PickupLocationScreenState extends State<PickupLocationScreen> {
  // Sylhet-এর initial location
  final LatLng initialLocation = LatLng(24.8949, 91.8687);

  // Map controller
  final MapController mapController = MapController();

  // User selected pickup location
  LatLng? selectedLocation;

  // User-এর current GPS location
  LatLng? currentLocation;

  // Selected location-এর address
  String selectedAddress = 'Please select a location from the map.';

  // Address খোঁজার সময় loading দেখাবে
  bool isLoadingAddress = false;

  // নতুন request এলে আগের request-এর result ignore করবে
  int addressRequestId = 0;

  // Prefer a nearby named neighbourhood/locality, then a named landmark.
  // The actual GPS coordinates are never changed by address lookup.
  Future<String?> _nearestPlace(LatLng point) async {
    // Overpass QL is a Dart multiline string. Escape the regex dollar sign.
    final query = '''
[out:json][timeout:20];
(
  nwr(around:1500,${point.latitude},${point.longitude})
    ["name"]["place"~"^(neighbourhood|quarter|suburb|locality|hamlet|village)\$"];
  nwr(around:500,${point.latitude},${point.longitude})["name"]["amenity"];
  nwr(around:500,${point.latitude},${point.longitude})["name"]["shop"];
  nwr(around:500,${point.latitude},${point.longitude})["name"]["tourism"];
  nwr(around:500,${point.latitude},${point.longitude})["name"]["office"];
  nwr(around:500,${point.latitude},${point.longitude})["name"]["highway"="bus_stop"];
);
out center;
''';

    final response = await http.post(
      Uri.parse('https://overpass.kumi.systems/api/interpreter'),
      body: {'data': query},
    ).timeout(const Duration(seconds: 25));

    if (response.statusCode != 200) return null;
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final elements = data['elements'] as List<dynamic>? ?? [];

    String? bestArea;
    String? bestLandmark;
    double areaDistance = double.infinity;
    double landmarkDistance = double.infinity;

    for (final item in elements) {
      if (item is! Map<String, dynamic>) continue;
      final tags = item['tags'];
      if (tags is! Map) continue;

      final name = (tags['name:en'] ?? tags['name'] ?? '').toString().trim();
      final center = item['center'];
      final lat = item['lat'] ?? (center is Map ? center['lat'] : null);
      final lon = item['lon'] ?? (center is Map ? center['lon'] : null);
      if (name.isEmpty || lat is! num || lon is! num) continue;

      final distance = const Distance().as(
        LengthUnit.Meter,
        point,
        LatLng(lat.toDouble(), lon.toDouble()),
      );
      final isArea = tags['place'] != null;
      if (isArea && distance < areaDistance) {
        areaDistance = distance;
        bestArea = name;
      } else if (!isArea && distance < landmarkDistance) {
        landmarkDistance = distance;
        bestLandmark = name;
      }
    }

    // These names are approximate; the selected GPS point remains unchanged.
    if (bestArea != null) return 'Near $bestArea';
    if (bestLandmark != null) return 'Near $bestLandmark';
    return null;
  }

  Future<void> _getAddressFromCoordinates(LatLng location) async {
    final requestId = ++addressRequestId;
    setState(() {
      isLoadingAddress = true;
      selectedAddress = 'Finding nearby place...';
    });
    final fallback =
        '${location.latitude.toStringAsFixed(6)}, ${location.longitude.toStringAsFixed(6)}';
    String address = fallback;
    String area = '';
    String? specificName;
    try {
      final url = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': location.latitude.toString(),
        'lon': location.longitude.toString(),
        'zoom': '18',
        'addressdetails': '1',
        'accept-language': 'en',
      });
      final response = await http.get(url, headers: {
        'Accept': 'application/json',
        'Accept-Language': 'en',
      }).timeout(const Duration(seconds: 12));
      if (!mounted || requestId != addressRequestId) return;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final parts = data['address'] is Map
            ? Map<String, dynamic>.from(data['address'] as Map)
            : <String, dynamic>{};
        // Road alone is not enough: it may hide a more familiar neighbourhood.
        final detail = parts['neighbourhood'] ??
            parts['quarter'] ??
            parts['suburb'] ??
            parts['residential'] ??
            parts['hamlet'] ??
            parts['village'] ??
            parts['locality'];
        specificName = detail?.toString().trim();
        area = (parts['city'] ??
                parts['town'] ??
                parts['county'] ??
                parts['city_district'] ??
                '')
            .toString()
            .trim();
        final display = (data['display_name'] ?? '').toString().trim();
        if (display.isNotEmpty) address = display;
      }
    } catch (_) {
      // Continue with the nearby-place lookup.
    }
    // Always try nearby named localities; even a named road may be too vague.
    try {
      final nearby = await _nearestPlace(location);
      if (!mounted || requestId != addressRequestId) return;
      if (nearby != null && nearby.isNotEmpty) {
        address = '$nearby${area.isEmpty ? '' : ', $area'}';
      } else if (specificName != null && specificName.isNotEmpty) {
        address =
            '$specificName${area.isEmpty || specificName == area ? '' : ', $area'}';
      }
    } catch (_) {
      if (specificName != null && specificName.isNotEmpty) {
        address =
            '$specificName${area.isEmpty || specificName == area ? '' : ', $area'}';
      }
    }
    if (!mounted || requestId != addressRequestId) return;
    setState(() {
      selectedAddress = address;
      isLoadingAddress = false;
    });
  }

  // Current GPS Location বের করার function
  Future<void> _getCurrentLocation() async {
    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please turn on Location Service.'),
          ),
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location permission denied. Please allow location in Chrome.',
            ),
          ),
        );
        return;
      }

      final Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      if (!mounted) return;

      final LatLng location = LatLng(
        position.latitude,
        position.longitude,
      );

      setState(() {
        currentLocation = location;
        selectedLocation = location;
      });

      mapController.move(location, 16);

      // Current location-এর address বের করা
      await _getAddressFromCoordinates(location);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Location error: $e'),
        ),
      );
    }
  }

  // Map-এ tap করলে pickup location এবং address update হবে
  void _selectLocation(LatLng point) {
    setState(() {
      selectedLocation = point;
    });

    _getAddressFromCoordinates(point);
  }

  @override
  void dispose() {
    // চলমান address request-এর result আর ব্যবহার হবে না
    addressRequestId++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool showRedPickupMarker = selectedLocation != null &&
        (currentLocation == null ||
            const Distance().as(
                  LengthUnit.Meter,
                  selectedLocation!,
                  currentLocation!,
                ) >
                10);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Select Pickup Location',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 1,
      ),
      body: Stack(
        children: [
          // OpenStreetMap
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: initialLocation,
              initialZoom: 14,
              onTap: (tapPosition, point) {
                _selectLocation(point);
              },
            ),
            children: [
              // Map Tiles
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.mediride',
              ),

              // Red Marker: selected pickup location
              if (showRedPickupMarker)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: selectedLocation!,
                      width: 60,
                      height: 60,
                      child: const Icon(
                        Icons.location_pin,
                        color: Colors.red,
                        size: 50,
                      ),
                    ),
                  ],
                ),

              // Blue Dot: current GPS location
              if (currentLocation != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: currentLocation!,
                      width: 30,
                      height: 30,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.blue,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white,
                            width: 4,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),

          // Instruction
          Positioned(
            top: 15,
            left: 15,
            right: 15,
            child: Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.location_on,
                    color: Colors.blue,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tap on the map to select your pickup location',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Current Location GPS Button
          Positioned(
            right: 15,
            bottom: 250,
            child: FloatingActionButton(
              heroTag: 'currentLocationButton',
              backgroundColor: Colors.white,
              foregroundColor: Colors.blue,
              onPressed: _getCurrentLocation,
              child: const Icon(Icons.my_location),
            ),
          ),

          // Bottom Location Details
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pickup Location',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Address দেখাবে
                    if (isLoadingAddress)
                      const Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Finding address...',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        selectedAddress,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.black87,
                        ),
                      ),

                    const SizedBox(height: 10),

                    if (selectedLocation != null)
                      Text(
                        'Latitude: ${selectedLocation!.latitude.toStringAsFixed(6)}\n'
                        'Longitude: ${selectedLocation!.longitude.toStringAsFixed(6)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),

                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: selectedLocation == null || isLoadingAddress
                            ? null
                            : () {
                                Navigator.pop(
                                  context,
                                  {
                                    'location': selectedLocation,
                                    'address': selectedAddress,
                                  },
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Confirm Pickup Location',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
