import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class BookingScreen extends StatefulWidget {
  final Map<String, dynamic> ambulance;

  const BookingScreen({
    super.key,
    required this.ambulance,
  });

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color navy = Color(0xFF0F2F64);
  static const Color background = Color(0xFFF4F7FC);

  final _formKey = GlobalKey<FormState>();

  final _pickupController = TextEditingController();
  final _destinationController = TextEditingController();
  final _patientNameController = TextEditingController();
  final _patientAgeController = TextEditingController();
  String? _guardianName;
  String? _guardianPhone;
  String? _guardianEmail;
  bool _guardianLoading = true;
  String? _guardianError;

  String _emergencyType = 'Accident';
  bool _isLoading = false;
  bool _locationLoading = false;
  bool _routeLoading = false;
  String? _routeError;
  double? _roadDistanceKm;
  double? _roadDurationMinutes;
  List<LatLng> _routePoints = [];
  int _routeRequestId = 0;

  int? get _ambulanceId => int.tryParse(
      (widget.ambulance['ambulance_id'] ?? widget.ambulance['id'] ?? '')
          .toString());
  String? get _driverId => widget.ambulance['driver_id']?.toString();
  String get _vehicleNumber =>
      widget.ambulance['vehicle_number']?.toString() ?? 'Unknown';

  @override
  void initState() {
    super.initState();
    _loadGuardianProfile();
    final pickup = widget.ambulance['pickup_location'];
    if (pickup is LatLng) {
      _pickupPoint = pickup;
      _pickupController.text = widget.ambulance['pickup_address']?.toString() ??
          '${pickup.latitude.toStringAsFixed(6)}, ${pickup.longitude.toStringAsFixed(6)}';
    }
  }

  Future<void> _loadGuardianProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (mounted)
        setState(() {
          _guardianLoading = false;
          _guardianError = 'Please log in to book an ambulance.';
        });
      return;
    }
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('name, phone, email')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted) return;
      final name = (profile?['name'] ?? '').toString().trim();
      final phone = (profile?['phone'] ?? '').toString().trim();
      final email = (profile?['email'] ?? user.email ?? '').toString().trim();
      setState(() {
        _guardianName = name;
        _guardianPhone = phone;
        _guardianEmail = email;
        _guardianLoading = false;
        _guardianError = (name.isEmpty || phone.isEmpty)
            ? 'Your registered name or phone is missing. Update your profile before booking.'
            : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _guardianLoading = false;
        _guardianError = 'Could not load registered contact details: $error';
      });
    }
  }

  Widget _guardianInfoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE0E7F1)),
      ),
      child: _guardianLoading
          ? const Row(children: [
              SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 12),
              Expanded(child: Text('Loading registered contact details...')),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _summaryRow('Name', _guardianName ?? ''),
              _summaryRow('Phone', _guardianPhone ?? ''),
              if ((_guardianEmail ?? '').isNotEmpty)
                _summaryRow('Email', _guardianEmail!),
              if (_guardianError != null) ...[
                const SizedBox(height: 8),
                Text(_guardianError!,
                    style: const TextStyle(color: Colors.red)),
                TextButton.icon(
                  onPressed: _loadGuardianProfile,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ]),
    );
  }

  // Receive the ambulance selected on HomeScreen.
  String get ambulanceName =>
      widget.ambulance['name']?.toString() ??
      widget.ambulance['type']?.toString() ??
      'Ambulance';

  LatLng? _pickupPoint;
  LatLng? _destinationPoint;

  // Demo pricing; adjust these rates to your business requirements.
  ({double base, double perKm}) get _rate {
    final type = ambulanceName.toLowerCase();
    if (type.contains('icu')) return (base: 1500, perKm: 100);
    if (type.contains('ccu')) return (base: 1000, perKm: 70);
    return (base: 500, perKm: 40);
  }

  double? get distanceKm => _roadDistanceKm;

  int? get estimatedFare {
    final km = _roadDistanceKm;
    if (km == null) return null;
    return (_rate.base + km * _rate.perKm).round();
  }

  // OSRM returns driving distance in metres and time in seconds.
  // Never fall back to straight-line distance for fare calculation.
  Future<void> _fetchRoadRoute() async {
    final pickup = _pickupPoint;
    final destination = _destinationPoint;
    final requestId = ++_routeRequestId;
    setState(() {
      _roadDistanceKm = null;
      _roadDurationMinutes = null;
      _routePoints = [];
      _routeError = null;
      _routeLoading = pickup != null && destination != null;
    });
    if (pickup == null || destination == null) return;
    try {
      final coordinates =
          '${pickup.longitude},${pickup.latitude};${destination.longitude},${destination.latitude}';
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/$coordinates'
        '?overview=full&geometries=geojson&steps=false',
      );
      final response = await http.get(uri, headers: {
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception('Routing server returned ${response.statusCode}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['code'] != 'Ok') {
        throw Exception('No drivable route was found');
      }
      final routes = data['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) {
        throw Exception('No drivable route was found');
      }
      final route = routes.first as Map<String, dynamic>;
      final geometry = route['geometry'] as Map<String, dynamic>;
      final coordinatesList = geometry['coordinates'] as List<dynamic>;
      final points = coordinatesList.map((coordinate) {
        final pair = coordinate as List<dynamic>;
        // GeoJSON order is longitude, latitude.
        return LatLng((pair[1] as num).toDouble(), (pair[0] as num).toDouble());
      }).toList();
      if (points.length < 2) throw Exception('Route geometry is unavailable');
      if (!mounted || requestId != _routeRequestId) return;
      setState(() {
        _roadDistanceKm = (route['distance'] as num).toDouble() / 1000;
        _roadDurationMinutes = (route['duration'] as num).toDouble() / 60;
        _routePoints = points;
        _routeLoading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _routeRequestId) return;
      setState(() {
        _routeLoading = false;
        _routeError = 'Road route unavailable: $e';
      });
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // Nominatim: make requests only on an explicit user action (no autocomplete).
  // Public endpoint is suitable for light testing, not production traffic.
  Future<Map<String, dynamic>> _nominatim(Uri url) async {
    final response = await http.get(url, headers: {
      'Accept': 'application/json',
      'Accept-Language': 'en',
    }).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Address service unavailable (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Unexpected address response');
    }
    return decoded;
  }

  Future<String> _reverseAddress(LatLng point) async {
    final result =
        await _nominatim(Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'lat': point.latitude.toString(),
      'lon': point.longitude.toString(),
      'format': 'json',
      'zoom': '18',
      'addressdetails': '1',
    }));
    return (result['display_name'] as String?)?.trim() ?? '';
  }

  void _setLocation(bool pickup, LatLng point, String address) {
    setState(() {
      if (pickup) {
        _pickupPoint = point;
        _pickupController.text = address;
      } else {
        _destinationPoint = point;
        _destinationController.text = address;
      }
    });
    _fetchRoadRoute();
  }

  Future<void> _applyPoint(bool pickup, LatLng point) async {
    setState(() => _locationLoading = true);
    try {
      final address = await _reverseAddress(point);
      if (!mounted) return;
      _setLocation(
          pickup,
          point,
          address.isNotEmpty
              ? address
              : '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}');
    } catch (_) {
      if (!mounted) return;
      _setLocation(pickup, point,
          '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}');
      _notice('Address could not be loaded. Coordinates were saved.');
    } finally {
      if (mounted) setState(() => _locationLoading = false);
    }
  }

  Future<void> _chooseLocation({required bool pickup}) async {
    final initial = pickup
        ? (_pickupPoint ?? const LatLng(24.8949, 91.8687))
        : (_destinationPoint ?? _pickupPoint ?? const LatLng(24.8949, 91.8687));
    final selected = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => _FareLocationPicker(
          title: pickup ? 'Select Pickup on Map' : 'Select Destination on Map',
          initial: initial,
        ),
      ),
    );
    if (!mounted || selected == null) return;
    await _applyPoint(pickup, selected);
  }

  Future<void> _searchAddress({required bool pickup}) async {
    final controller = pickup ? _pickupController : _destinationController;
    final query = controller.text.trim();
    if (query.isEmpty) {
      _notice('Enter an address to search.');
      return;
    }
    setState(() => _locationLoading = true);
    try {
      final response = await http.get(
        Uri.https('nominatim.openstreetmap.org', '/search', {
          'q': query,
          'format': 'json',
          'limit': '1',
          'countrycodes': 'bd',
        }),
        headers: {'Accept': 'application/json', 'Accept-Language': 'en'},
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) throw Exception('Search unavailable');
      final results = jsonDecode(response.body) as List<dynamic>;
      if (results.isEmpty) {
        _notice('Address not found. Try a more specific place in Bangladesh.');
        return;
      }
      final place = results.first as Map<String, dynamic>;
      final point = LatLng(double.parse(place['lat'].toString()),
          double.parse(place['lon'].toString()));
      if (!mounted) return;
      _setLocation(pickup, point, place['display_name'].toString());
      _notice('Location found and pinned.');
    } catch (error) {
      _notice('Address search failed: $error');
    } finally {
      if (mounted) setState(() => _locationLoading = false);
    }
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _locationLoading = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Please enable location services.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission is required.');
      }
      final position = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      // _applyPoint owns the loading state while reverse geocoding.
      await _applyPoint(true, LatLng(position.latitude, position.longitude));
    } catch (error) {
      _notice('Could not get current location: $error');
    } finally {
      if (mounted) setState(() => _locationLoading = false);
    }
  }

  Widget _locationField({required bool pickup}) {
    final controller = pickup ? _pickupController : _destinationController;
    final point = pickup ? _pickupPoint : _destinationPoint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: controller,
          validator: _validateRequired,
          onChanged: (_) {
            // Typed text is not a verified coordinate. Search or pin again.
            setState(() {
              if (pickup) {
                _pickupPoint = null;
              } else {
                _destinationPoint = null;
              }
            });
            _fetchRoadRoute();
          },
          decoration: InputDecoration(
            labelText: pickup ? 'Pickup Location' : 'Destination',
            hintText: pickup ? 'Search pickup address' : 'Search destination',
            prefixIcon: Icon(pickup ? Icons.my_location : Icons.location_on,
                color: primaryBlue),
            suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: 'Search address',
                onPressed: _locationLoading
                    ? null
                    : () => _searchAddress(pickup: pickup),
                icon: const Icon(Icons.search, color: primaryBlue),
              ),
              IconButton(
                tooltip: 'Select on map',
                onPressed: _locationLoading
                    ? null
                    : () => _chooseLocation(pickup: pickup),
                icon: const Icon(Icons.map_outlined, color: primaryBlue),
              ),
            ]),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
          ),
        ),
        const SizedBox(height: 6),
        if (point != null)
          const Text('Location pinned ✓',
              style: TextStyle(color: Colors.green, fontSize: 12)),
        if (pickup)
          TextButton.icon(
            onPressed: _locationLoading ? null : _useCurrentLocation,
            icon: const Icon(Icons.gps_fixed),
            label: const Text('Use Current Location'),
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  @override
  void dispose() {
    _pickupController.dispose();
    _destinationController.dispose();
    _patientNameController.dispose();
    _patientAgeController.dispose();
    super.dispose();
  }

  String? _validateRequired(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'This field is required';
    }
    return null;
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: navy,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        validator: validator ?? _validateRequired,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon, color: primaryBlue),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(
              color: Color(0xFFE0E7F1),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(
              color: Color(0xFFE0E7F1),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(
              color: primaryBlue,
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _summaryRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.black54,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value.isEmpty ? 'Not provided' : value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: navy,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmBooking() async {
    if (_isLoading) return;
    if (_guardianLoading ||
        _guardianError != null ||
        (_guardianName ?? '').isEmpty ||
        (_guardianPhone ?? '').isEmpty) {
      _notice(
          'Registered guardian name and phone are required. Please check your profile.');
      return;
    }
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_pickupPoint == null ||
        _destinationPoint == null ||
        estimatedFare == null ||
        _routeLoading) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Select both locations and wait for a valid road route before booking.')),
      );
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in before booking.'),
        ),
      );
      return;
    }

    if (_ambulanceId == null || _driverId == null || _driverId!.isEmpty) {
      _notice('Select a specific available ambulance from Home first.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Recheck the selected vehicle just before creating a request.
      final vehicle = await Supabase.instance.client
          .from('ambulances')
          .select('id, driver_id, status, latitude, longitude')
          .eq('id', _ambulanceId!)
          .eq('driver_id', _driverId!)
          .eq('status', 'available')
          .maybeSingle();
      if (vehicle == null) {
        throw Exception(
            'Selected ambulance is no longer available. Choose another.');
      }
      final lat = (vehicle['latitude'] as num?)?.toDouble();
      final lon = (vehicle['longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) {
        throw Exception('Selected driver has no GPS location.');
      }
      // Verify the route once more immediately before submitting.
      await _fetchRoadRoute();
      if (_roadDistanceKm == null || estimatedFare == null) {
        throw Exception('Road routing failed. Please retry before booking.');
      }
      // Normalize the type before sending it to Supabase.
      final bookingType = (widget.ambulance['booking_type'] ?? 'normal')
          .toString()
          .trim()
          .toLowerCase();
      if (bookingType != 'normal' && bookingType != 'emergency') {
        throw Exception('Unsupported booking type: $bookingType');
      }
      await Supabase.instance.client.from('bookings').insert({
        'ambulance_id': _ambulanceId!,
        'driver_id': _driverId!,
        'user_id': user.id,
        'pickup_address': _pickupController.text.trim(),
        'pickup_latitude': _pickupPoint!.latitude,
        'pickup_longitude': _pickupPoint!.longitude,
        'destination_latitude': _destinationPoint!.latitude,
        'destination_longitude': _destinationPoint!.longitude,
        'destination_address': _destinationController.text.trim(),
        'patient_name': _patientNameController.text.trim(),
        'patient_age': int.parse(_patientAgeController.text.trim()),
        'patient_phone':
            _guardianPhone!, // Existing DB column stores booking contact (guardian) phone.
        'emergency_type': _emergencyType,
        'booking_type': bookingType,
        'is_emergency': bookingType == 'emergency',
        'fare': estimatedFare!,
        'status': 'pending',
      });

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: Colors.green,
                size: 65,
              ),
              SizedBox(height: 14),
              Text(
                'Booking Submitted!',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
              SizedBox(height: 10),
              Text(
                'Your booking has been saved. '
                'Please wait for a driver to respond.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Booking failed: $error'),
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _routePreview() {
    final hasRoute = _routePoints.length >= 2;
    return Container(
      margin: const EdgeInsets.only(bottom: 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE1E8F3)),
        boxShadow: [
          BoxShadow(
            color: navy.withOpacity(0.045),
            blurRadius: 20,
            offset: const Offset(0, 8),
          )
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 16, 17, 12),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.route_rounded, color: primaryBlue),
            ),
            const SizedBox(width: 12),
            const Expanded(
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your driving route',
                    style: TextStyle(
                      color: navy,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    )),
                SizedBox(height: 3),
                Text('Road-based distance and fare',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blueGrey,
                    )),
              ],
            )),
            if (_routeLoading)
              const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2)),
            if (_routeError != null)
              IconButton(
                tooltip: 'Retry route',
                onPressed: _fetchRoadRoute,
                icon: const Icon(Icons.refresh_rounded, color: primaryBlue),
              ),
          ]),
        ),
        ClipRRect(
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(22),
            bottomRight: Radius.circular(22),
          ),
          child: SizedBox(
            height: 250,
            child: hasRoute
                ? FlutterMap(
                    key: ValueKey(
                        'route-${_routePoints.first.latitude}-${_routePoints.last.longitude}'),
                    options: MapOptions(
                      initialCameraFit: CameraFit.coordinates(
                        coordinates: _routePoints,
                        padding: const EdgeInsets.all(42),
                      ),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.mediride.app',
                      ),
                      PolylineLayer(polylines: [
                        Polyline(
                            points: _routePoints,
                            strokeWidth: 5,
                            color: primaryBlue),
                      ]),
                      MarkerLayer(markers: [
                        Marker(
                            point: _pickupPoint!,
                            width: 44,
                            height: 44,
                            child: const Icon(Icons.location_on,
                                color: Color(0xFF16A34A), size: 40)),
                        Marker(
                            point: _destinationPoint!,
                            width: 44,
                            height: 44,
                            child: const Icon(Icons.location_on,
                                color: Color(0xFFDC2626), size: 40)),
                      ]),
                      RichAttributionWidget(attributions: [
                        TextSourceAttribution('OpenStreetMap contributors'),
                      ]),
                    ],
                  )
                : Container(
                    color: const Color(0xFFF0F5FD),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                            _routeError == null
                                ? Icons.map_outlined
                                : Icons.error_outline,
                            size: 39,
                            color: primaryBlue),
                        const SizedBox(height: 12),
                        Text(
                            _routeError ??
                                (_routeLoading
                                    ? 'Calculating the driving route...'
                                    : 'Choose pickup and destination to preview the route'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: navy, fontSize: 13)),
                      ],
                    ),
                  ),
          ),
        ),
        if (hasRoute)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Row(children: [
              Expanded(
                  child: _metric(Icons.route, 'Road distance',
                      '${_roadDistanceKm!.toStringAsFixed(2)} km')),
              const SizedBox(width: 12),
              Expanded(
                  child: _metric(Icons.schedule, 'Estimated drive',
                      '${_roadDurationMinutes!.ceil()} min')),
            ]),
          ),
      ]),
    );
  }

  Widget _metric(IconData icon, String title, String value) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F7FC),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(children: [
          Icon(icon, color: primaryBlue, size: 21),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(color: Colors.blueGrey, fontSize: 11)),
              const SizedBox(height: 3),
              Text(value,
                  style: const TextStyle(
                      color: navy, fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          )),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: navy,
        elevation: 0,
        title: const Text(
          'Book an Ambulance',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Pickup and destination
                _sectionTitle(
                  '01  Trip Details',
                  'Where should the ambulance pick up the patient?',
                ),

                _locationField(pickup: true),
                _locationField(pickup: false),
                if (_locationLoading)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(),
                  ),
                if (distanceKm != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      'Road distance: ${distanceKm!.toStringAsFixed(2)} km',
                      style: const TextStyle(
                          color: navy, fontWeight: FontWeight.w600),
                    ),
                  ),
                const SizedBox(height: 12),
                _routePreview(),

                // Patient information
                _sectionTitle(
                  '02  Patient Information',
                  'Enter details of the patient who needs the ambulance.',
                ),

                _buildTextField(
                  label: 'Patient Name',
                  hint: 'Enter full name',
                  icon: Icons.person_rounded,
                  controller: _patientNameController,
                ),

                _buildTextField(
                  label: 'Patient Age',
                  hint: 'Enter age in years',
                  icon: Icons.cake_rounded,
                  controller: _patientAgeController,
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter patient age';
                    }

                    final age = int.tryParse(value.trim());

                    if (age == null || age < 0 || age > 120) {
                      return 'Enter an age between 0 and 120';
                    }

                    return null;
                  },
                ),

                _sectionTitle(
                  'Guardian / Booking Contact',
                  'These details are taken from your registered account.',
                ),
                _guardianInfoCard(),

                const SizedBox(height: 8),

                // Emergency type
                _sectionTitle(
                  '03  Emergency Type',
                  'Select the reason for ambulance service.',
                ),

                DropdownButtonFormField<String>(
                  value: _emergencyType,
                  isExpanded: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      Icons.medical_services_rounded,
                      color: primaryBlue,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Accident',
                      child: Text('Accident'),
                    ),
                    DropdownMenuItem(
                      value: 'Heart Problem',
                      child: Text('Heart Problem'),
                    ),
                    DropdownMenuItem(
                      value: 'Breathing Problem',
                      child: Text('Breathing Problem'),
                    ),
                    DropdownMenuItem(
                      value: 'Pregnancy',
                      child: Text('Pregnancy'),
                    ),
                    DropdownMenuItem(
                      value: 'Other',
                      child: Text('Other'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _emergencyType = value);
                    }
                  },
                ),

                const SizedBox(height: 28),

                // Booking summary: no duplicate ambulance cards
                _sectionTitle(
                  '04  Booking Summary',
                  'Check your details before confirming.',
                ),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFFE0E7F1),
                    ),
                  ),
                  child: Column(
                    children: [
                      _summaryRow(
                        'Pickup',
                        _pickupController.text.trim(),
                      ),
                      _summaryRow(
                        'Destination',
                        _destinationController.text.trim(),
                      ),
                      _summaryRow(
                        'Ambulance',
                        '$ambulanceName Ambulance',
                      ),
                      _summaryRow(
                        'Patient',
                        _patientNameController.text.trim(),
                      ),
                      _summaryRow(
                        'Age',
                        _patientAgeController.text.trim(),
                      ),
                      _summaryRow(
                        'Guardian Name',
                        _guardianName ?? '',
                      ),
                      _summaryRow(
                        'Guardian Phone',
                        _guardianPhone ?? '',
                      ),
                      _summaryRow(
                        'Emergency',
                        _emergencyType,
                      ),
                      _summaryRow(
                          'Distance',
                          distanceKm == null
                              ? 'Select pickup and destination'
                              : '${distanceKm!.toStringAsFixed(2)} km (driving route)'),
                      _summaryRow('Rate',
                          '৳${_rate.base.toStringAsFixed(0)} base + ৳${_rate.perKm.toStringAsFixed(0)}/km'),
                      const Divider(height: 28),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Estimated Road Fare',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: navy,
                            ),
                          ),
                          Text(
                            estimatedFare == null
                                ? 'Waiting for road route'
                                : '৳$estimatedFare',
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                              color: primaryBlue,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Confirm booking
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: (_isLoading ||
                            _guardianLoading ||
                            _guardianError != null ||
                            _routeLoading ||
                            estimatedFare == null)
                        ? null
                        : _confirmBooking,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryBlue,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Send Booking Request',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Map tap selects an exact coordinate; addresses are entered separately.
class _FareLocationPicker extends StatefulWidget {
  final String title;
  final LatLng initial;
  const _FareLocationPicker({required this.title, required this.initial});

  @override
  State<_FareLocationPicker> createState() => _FareLocationPickerState();
}

class _FareLocationPickerState extends State<_FareLocationPicker> {
  late LatLng _selected;

  @override
  void initState() {
    super.initState();
    // Show the searched (or previously selected) coordinate immediately.
    _selected = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              options: MapOptions(
                initialCenter: widget.initial,
                initialZoom: 16,
                onTap: (_, point) => setState(() => _selected = point),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.mediride.app',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _selected,
                      width: 48,
                      height: 48,
                      child: const Icon(
                        Icons.location_pin,
                        size: 44,
                        color: Colors.red,
                      ),
                    ),
                  ],
                ),
                RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  '${_selected.latitude.toStringAsFixed(5)}, '
                  '${_selected.longitude.toStringAsFixed(5)}',
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, _selected),
                    child: const Text('Use This Location'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
