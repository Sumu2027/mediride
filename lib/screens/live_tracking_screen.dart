import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LiveTrackingScreen extends StatefulWidget {
  final int bookingId;
  final int ambulanceId;
  const LiveTrackingScreen(
      {super.key, required this.bookingId, required this.ambulanceId});

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen> {
  static const blue = Color(0xFF2563EB);
  final _supabase = Supabase.instance.client;
  final MapController _mapController = MapController();
  Timer? _poller;
  LatLng? _ambulancePosition;
  LatLng? _pickupPosition;
  LatLng? _destinationPosition;
  String _status = 'accepted';
  String? _error;
  DateTime? _lastUpdated;
  bool _loading = true;
  bool _fetching = false;
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poller = Timer.periodic(const Duration(seconds: 8), (_) => _refresh());
  }

  double? _number(dynamic value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');

  LatLng? _point(dynamic lat, dynamic lon) {
    final a = _number(lat);
    final b = _number(lon);
    if (a == null || b == null || a < -90 || a > 90 || b < -180 || b > 180)
      return null;
    return LatLng(a, b);
  }

  bool get _active =>
      ['accepted', 'arrived', 'in_progress', 'started'].contains(_status);

  Future<void> _refresh() async {
    if (_fetching || !mounted) return;
    _fetching = true;
    try {
      final uid = _supabase.auth.currentUser?.id;
      if (uid == null) throw Exception('Please sign in again.');
      // Restrict the booking to the authenticated patient; never trust only a booking ID.
      final booking = await _supabase
          .from('bookings')
          .select(
              'id, status, ambulance_id, pickup_latitude, pickup_longitude, destination_latitude, destination_longitude')
          .eq('id', widget.bookingId)
          .eq('user_id', uid)
          .maybeSingle();
      if (booking == null)
        throw Exception('Booking not found or access denied.');
      if (booking['ambulance_id']?.toString() !=
          widget.ambulanceId.toString()) {
        throw Exception('The assigned ambulance has changed.');
      }
      final status = (booking['status'] ?? '').toString().toLowerCase();
      final pickup =
          _point(booking['pickup_latitude'], booking['pickup_longitude']);
      final destination = _point(
          booking['destination_latitude'], booking['destination_longitude']);
      LatLng? position;
      if (['accepted', 'arrived', 'in_progress', 'started'].contains(status)) {
        // Supabase RLS must permit this patient to read ONLY their assigned ambulance.
        final ambulance = await _supabase
            .from('ambulances')
            .select('latitude, longitude')
            .eq('id', widget.ambulanceId)
            .maybeSingle();
        if (ambulance != null)
          position = _point(ambulance['latitude'], ambulance['longitude']);
      }
      if (!mounted) return;
      final changed = position != null &&
          (_ambulancePosition == null ||
              _ambulancePosition!.latitude != position.latitude ||
              _ambulancePosition!.longitude != position.longitude);
      setState(() {
        _status = status;
        _pickupPosition = pickup;
        _destinationPosition = destination;
        _ambulancePosition = position;
        _error = null;
        _loading = false;
        if (changed) _lastUpdated = DateTime.now();
      });
      final LatLng? newPosition = position;
      if (_follow && changed && newPosition != null) {
        final LatLng target = newPosition;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _mapController.move(target, _mapController.camera.zoom);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    } finally {
      _fetching = false;
    }
  }

  @override
  void dispose() {
    _poller?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Marker _marker(LatLng point, IconData icon, Color color) => Marker(
        point: point,
        width: 54,
        height: 54,
        child: Container(
          decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 3),
              boxShadow: const [
                BoxShadow(color: Colors.black12, blurRadius: 8)
              ]),
          child: Icon(icon, color: color, size: 27),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final center = _ambulancePosition ??
        _pickupPosition ??
        _destinationPosition ??
        const LatLng(24.8949, 91.8687);
    final markers = <Marker>[
      if (_pickupPosition != null)
        _marker(_pickupPosition!, Icons.trip_origin, Colors.green),
      if (_destinationPosition != null)
        _marker(_destinationPosition!, Icons.local_hospital, Colors.red),
      if (_active && _ambulancePosition != null)
        _marker(_ambulancePosition!, Icons.local_shipping, blue),
    ];
    return Scaffold(
      appBar: AppBar(
          title: Text('Track Ambulance • #${widget.bookingId}'),
          actions: [
            IconButton(
                tooltip: 'Refresh',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh))
          ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            'Booking status: ${_status.replaceAll('_', ' ').toUpperCase()}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(height: 5),
                        Text(
                            !_active
                                ? 'Tracking is unavailable after the trip ends or before acceptance.'
                                : _ambulancePosition == null
                                    ? 'Waiting for driver GPS coordinates or location access.'
                                    : 'Ambulance location refreshes approximately every 8 seconds while this screen is open.',
                            style: const TextStyle(
                                color: Colors.black54, fontSize: 12)),
                        if (_error != null)
                          Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(_error!,
                                  style: const TextStyle(
                                      color: Colors.red, fontSize: 12))),
                      ])),
              Expanded(
                  child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                    initialCenter: center,
                    initialZoom: 14,
                    onPositionChanged: (_, hasGesture) {
                      if (hasGesture) _follow = false;
                    }),
                children: [
                  TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.mediride.app'),
                  MarkerLayer(markers: markers),
                  const RichAttributionWidget(attributions: [
                    TextSourceAttribution('OpenStreetMap contributors')
                  ]),
                ],
              )),
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(
                        child: Text(
                            _lastUpdated == null
                                ? 'Waiting for a location update'
                                : 'Last new position observed: ${TimeOfDay.fromDateTime(_lastUpdated!).format(context)}',
                            style: const TextStyle(fontSize: 12))),
                    TextButton.icon(
                        onPressed: () {
                          _follow = true;
                          if (_ambulancePosition != null)
                            _mapController.move(_ambulancePosition!, 15);
                        },
                        icon: const Icon(Icons.my_location),
                        label: const Text('Follow')),
                  ])),
            ]),
    );
  }
}
