import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../quick_message_screen.dart';
import 'driver_trip_history_screen.dart';
import 'edit_driver_profile_screen.dart';

class DriverDashboard extends StatefulWidget {
  const DriverDashboard({super.key});

  @override
  State<DriverDashboard> createState() => _DriverDashboardState();
}

class _DriverDashboardState extends State<DriverDashboard> {
  static const navy = Color(0xFF102A52);
  static const blue = Color(0xFF2563EB);
  static const bg = Color(0xFFF3F6FC);
  static const green = Color(0xFF059669);
  final _db = Supabase.instance.client;
  final _mapController = MapController();
  StreamSubscription<Position>? _positionSubscription;
  LatLng? _location;
  Map<String, dynamic>? _ambulance;
  Map<String, dynamic>? _profile;
  Stream<List<Map<String, dynamic>>>? _requestsStream;
  bool _requestActionBusy = false;
  bool _loading = true;
  bool _busy = false;
  // True for both available and busy: GPS must stay active during trips.
  // New booking availability is determined separately by ambulance.status.
  bool _online = false;
  bool _mapReady = false;
  bool _gpsLoading = false;
  bool _syncing = false;
  bool _gpsStarting = false;
  String _locationStatus = 'Checking GPS...';
  DateTime? _lastSync;
  DateTime? _lastAttempt;
  Position? _lastPosition;
  Completer<Position>? _gpsWaiter;
  double _averageRating = 0;
  int _totalReviews = 0;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final user = _db.auth.currentUser;
      if (user == null) throw Exception('Please sign in again.');
      final profile = await _db
          .from('profiles')
          .select('name,email,phone,role,avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      final row = await _db
          .from('ambulances')
          .select(
            'id,driver_id,type,vehicle_number,price,status,latitude,longitude',
          )
          .eq('driver_id', user.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _requestsStream = _db
            .from('bookings')
            .stream(primaryKey: ['id'])
            .eq('driver_id', user.id);
        _profile = profile;
        _ambulance = row;
        _online = row?['status'] == 'available' || row?['status'] == 'busy';
        _loading = false;
        final lat = (row?['latitude'] as num?)?.toDouble();
        final lng = (row?['longitude'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          _location = LatLng(lat, lng);
          _locationStatus = 'Last saved location (not a fresh GPS fix)';
        }
      });
      // Start GPS in the background; never block the dashboard UI on a GPS fix.
      _startLocation();
      _loadDriverRating();
    } catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _locationStatus = 'Load failed: $e';
        });
    }
  }

  Future<void> _loadDriverRating() async {
    final user = _db.auth.currentUser;
    if (user == null) return;

    try {
      final rows = await _db
          .from('ratings')
          .select('rating')
          .eq('driver_id', user.id);

      final ratingRows = List<Map<String, dynamic>>.from(rows);

      final total = ratingRows.length;

      final sum = ratingRows.fold<double>(
        0,
        (previous, row) =>
            previous + ((row['rating'] as num?)?.toDouble() ?? 0),
      );

      if (!mounted) return;

      setState(() {
        _totalReviews = total;
        _averageRating = total == 0 ? 0 : sum / total;
      });
    } catch (e) {
      debugPrint('Could not load driver ratings: $e');
    }
  }

  Future<void> _checkPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Enable location services first.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Allow location permission in your browser.');
    }
  }

  Future<void> _startLocation() async {
    if (_gpsLoading || _gpsStarting) return;
    _gpsStarting = true;
    if (mounted) setState(() => _gpsLoading = true);
    try {
      await _checkPermission();
      // Web does not support getLastKnownPosition().
      // Keep any fresh position already received from the stream.
      await _positionSubscription?.cancel();
      _positionSubscription =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low,
              distanceFilter: 15,
            ),
          ).listen(
            (position) {
              _updatePosition(position);
              if (_online) _syncLocation(position);
            },
            onError: (Object e) {
              if (mounted) setState(() => _locationStatus = 'GPS error: $e');
            },
          );
      // Request a GPS fix in parallel. Do not force a short 10-second timeout.
      Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.low)
          .then((position) {
            if (!mounted) return;
            _updatePosition(position);
            if (_online) _syncLocation(position);
          })
          .catchError((Object e) {
            if (mounted && _lastPosition == null) {
              setState(() => _locationStatus = 'Waiting for GPS: $e');
            }
          });
    } catch (e) {
      if (mounted) setState(() => _locationStatus = '$e');
    } finally {
      _gpsStarting = false;
      if (mounted) setState(() => _gpsLoading = false);
    }
  }

  void _updatePosition(Position position) {
    if (!mounted) return;
    _lastPosition = position;
    if (_gpsWaiter != null && !_gpsWaiter!.isCompleted) {
      _gpsWaiter!.complete(position);
    }
    final point = LatLng(position.latitude, position.longitude);
    setState(() {
      _location = point;
      _locationStatus = 'GPS ready';
    });
    if (_mapReady) _mapController.move(point, 15);
  }

  Future<void> _syncLocation(Position position) async {
    final ambulance = _ambulance;
    if (!_online || ambulance == null || _syncing) return;
    final now = DateTime.now();
    if (_lastAttempt != null && now.difference(_lastAttempt!).inSeconds < 10)
      return;
    _lastAttempt = now;
    _syncing = true;
    try {
      await _db
          .from('ambulances')
          .update({
            'latitude': position.latitude,
            'longitude': position.longitude,
          })
          .eq('id', ambulance['id'])
          .eq('driver_id', _db.auth.currentUser!.id);
      _lastSync = DateTime.now();
      if (mounted) setState(() => _locationStatus = 'GPS synced');
    } catch (e) {
      if (mounted) setState(() => _locationStatus = 'GPS sync failed: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _setOnline(bool value) async {
    if (_busy || _ambulance == null || value == _online) return;
    if (_ambulance?['status'] == 'busy') {
      _notice(
        'Availability cannot be changed during an active trip. GPS remains active.',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      Position? position;
      if (value) {
        await _checkPermission();
        // Use an already obtained GPS fix immediately; do not wait again.
        position = _lastPosition;
        if (position != null &&
            DateTime.now().difference(position.timestamp).abs() >
                const Duration(minutes: 2)) {
          position = null;
        }
        if (position == null) {
          if (mounted)
            setState(() => _locationStatus = 'Waiting for GPS location...');
          // Use the same GPS stream as the map instead of repeatedly requesting
          // a separate fix. Chrome may take much longer than 10 seconds.
          _gpsWaiter ??= Completer<Position>();
          if (_positionSubscription == null) {
            await _startLocation();
          }
          // Another GPS callback may have arrived while starting the stream.
          position = _lastPosition;
          if (position == null ||
              DateTime.now().difference(position.timestamp).abs() >
                  const Duration(minutes: 2)) {
            try {
              position = await _gpsWaiter!.future.timeout(
                const Duration(seconds: 90),
              );
            } on TimeoutException {
              throw Exception(
                'GPS location is still unavailable. Check device Location Services '
                'and browser permission, then try again.',
              );
            } finally {
              _gpsWaiter = null;
            }
          } else {
            _gpsWaiter = null;
          }
        }
        // Require a fresh fix before advertising the ambulance online.
        if (DateTime.now().difference(position.timestamp).abs() >
            const Duration(minutes: 2)) {
          throw Exception('GPS location is outdated. Refresh GPS and retry.');
        }
      }
      final updates = <String, dynamic>{
        'status': value ? 'available' : 'offline',
        if (position != null) 'latitude': position.latitude,
        if (position != null) 'longitude': position.longitude,
      };
      final updated = await _db
          .from('ambulances')
          .update(updates)
          .eq('id', _ambulance!['id'])
          .eq('driver_id', _db.auth.currentUser!.id)
          .select('id,status,latitude,longitude')
          .maybeSingle();
      if (updated == null)
        throw Exception('Update denied. Check RLS policies.');
      if (!mounted) return;
      setState(() {
        _online = updated['status'] == 'available';
        _ambulance = {...?_ambulance, ...updated};
        if (position != null) _lastSync = DateTime.now();
      });
      if (position != null) _updatePosition(position);
      _notice(
        value ? 'You are online and visible to patients.' : 'You are offline.',
      );
    } catch (e) {
      if (e is TimeoutException) {
        _notice('Location request timed out. Refresh GPS and try again.');
      } else {
        _notice('Could not change availability: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Only requests addressed to the signed-in driver are queried.
  // Enforce the same restriction using Supabase RLS policies.
  Future<void> _respondToRequest(
    Map<String, dynamic> booking,
    bool accept,
  ) async {
    if (_requestActionBusy) return;
    final user = _db.auth.currentUser;
    final ambulance = _ambulance;
    if (user == null || ambulance == null) return;
    if (accept && _ambulance?['status'] != 'available') {
      _notice('Go online before accepting a request.');
      return;
    }
    setState(() => _requestActionBusy = true);
    try {
      // Conditional update avoids accepting an already processed request.
      final changed = await _db
          .from('bookings')
          .update({'status': accept ? 'accepted' : 'rejected'})
          .eq('id', booking['id'])
          .eq('driver_id', user.id)
          .eq('ambulance_id', ambulance['id'])
          .eq('status', 'pending')
          .select('id,status')
          .maybeSingle();
      if (changed == null) {
        throw Exception('Request is no longer pending. Refresh the list.');
      }
      if (accept) {
        final updated = await _db
            .from('ambulances')
            .update({'status': 'busy'})
            .eq('id', ambulance['id'])
            .eq('driver_id', user.id)
            .eq('status', 'available')
            .select('id,status')
            .maybeSingle();
        if (updated == null) {
          _notice(
            'Booking accepted, but ambulance status was not updated. Check database policies.',
          );
        } else if (mounted) {
          setState(() {
            _ambulance = {...?_ambulance, ...updated};
            // Busy means unavailable for new requests, not GPS offline.
            _online = true;
          });
        }
      }
      _notice(accept ? 'Request accepted.' : 'Request rejected.');
    } catch (e) {
      _notice('Could not update request: $e');
    } finally {
      if (mounted) setState(() => _requestActionBusy = false);
    }
  }

  Future<void> _advanceTrip(Map<String, dynamic> booking) async {
    if (_requestActionBusy) return;
    final user = _db.auth.currentUser;
    final ambulance = _ambulance;
    if (user == null || ambulance == null) return;

    final current = booking['status']?.toString();
    final next = switch (current) {
      'accepted' => 'arrived',
      'arrived' => 'in_progress',
      'in_progress' => 'completed',
      _ => null,
    };
    if (next == null) return;

    setState(() => _requestActionBusy = true);
    try {
      final changed = await _db
          .from('bookings')
          .update({'status': next})
          .eq('id', booking['id'])
          .eq('driver_id', user.id)
          .eq('ambulance_id', ambulance['id'])
          .eq('status', current!)
          .select('id,status')
          .maybeSingle();
      if (changed == null) {
        throw Exception('Trip status changed elsewhere. Refresh and retry.');
      }

      if (next == 'completed') {
        // Only make this ambulance available if no other active trip exists.
        final otherActive = await _db
            .from('bookings')
            .select('id')
            .eq('ambulance_id', ambulance['id'])
            .inFilter('status', ['accepted', 'arrived', 'in_progress'])
            .neq('id', booking['id'])
            .limit(1);
        if (otherActive.isEmpty) {
          final updated = await _db
              .from('ambulances')
              .update({'status': 'available'})
              .eq('id', ambulance['id'])
              .eq('driver_id', user.id)
              .eq('status', 'busy')
              .select('id,status')
              .maybeSingle();
          if (updated == null) {
            _notice(
              'Trip completed, but ambulance availability was not updated. Check RLS.',
            );
          } else if (mounted) {
            setState(() {
              _ambulance = {...?_ambulance, ...updated};
              _online = true;
            });
            if (_lastPosition != null) _syncLocation(_lastPosition!);
          }
        } else {
          _notice(
            'Trip completed. Ambulance remains busy for another active booking.',
          );
        }
      }
      _notice('Trip updated: ${next.replaceAll('_', ' ')}');
    } catch (e) {
      _notice('Could not update trip: $e');
    } finally {
      if (mounted) setState(() => _requestActionBusy = false);
    }
  }

  // Supabase booking flags determine whether this is an SOS request.
  bool _isEmergencyBooking(Map<String, dynamic> booking) {
    final type = booking['booking_type']?.toString().trim().toLowerCase();
    final flag = booking['is_emergency'];
    return type == 'emergency' || flag == true || flag == 'true';
  }

  Widget _ratingSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _surface,
      child: Row(
        children: [
          Container(
            height: 55,
            width: 55,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7E6),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.star_rounded,
              color: Color(0xFFF59E0B),
              size: 32,
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Driver Rating',
                  style: TextStyle(
                    color: navy,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: Color(0xFFF59E0B),
                      size: 20,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _averageRating.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: navy,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '($_totalReviews reviews)',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.blueGrey,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  _totalReviews == 0
                      ? 'No customer reviews yet'
                      : 'Based on customer feedback',
                  style: const TextStyle(color: Colors.blueGrey, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bookingRequests() {
    final stream = _requestsStream;
    if (stream == null)
      return _infoTile(
        Icons.info_outline,
        'Booking requests',
        'Sign in as a driver to view requests.',
      );
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _infoTile(
            Icons.error_outline,
            'Requests unavailable',
            'Check bookings SELECT RLS and Realtime: ${snapshot.error}',
          );
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final rows =
            snapshot.data!
                .where(
                  (b) =>
                      b['ambulance_id']?.toString() ==
                          _ambulance?['id']?.toString() &&
                      [
                        'pending',
                        'accepted',
                        'arrived',
                        'in_progress',
                      ].contains(b['status']),
                )
                .toList()
              ..sort((a, b) {
                // Pending SOS requests appear first, followed by other requests.
                final aPriority =
                    a['status'] == 'pending' && _isEmergencyBooking(a);
                final bPriority =
                    b['status'] == 'pending' && _isEmergencyBooking(b);
                if (aPriority != bPriority) return aPriority ? -1 : 1;
                return (b['created_at']?.toString() ?? '').compareTo(
                  a['created_at']?.toString() ?? '',
                );
              });
        if (rows.isEmpty) {
          return _infoTile(
            Icons.notifications_none_rounded,
            'No booking requests',
            'New requests for your ambulance will appear here.',
          );
        }
        return Column(
          children: rows.map((booking) {
            final status = booking['status']?.toString() ?? 'pending';
            final isEmergency = _isEmergencyBooking(booking);
            final pending = status == 'pending';
            final stageLabel =
                {
                  'pending': 'PENDING',
                  'accepted': 'ACCEPTED',
                  'arrived': 'ARRIVED',
                  'in_progress': 'IN PROGRESS',
                }[status] ??
                status.toUpperCase();
            final nextLabel = {
              'accepted': 'Arrived at Pickup',
              'arrived': 'Start Trip',
              'in_progress': 'Complete Trip',
            }[status];
            final patient = booking['patient_name']?.toString() ?? 'Patient';
            final pickup =
                booking['pickup_address']?.toString() ?? 'Not provided';
            final destination =
                booking['destination_address']?.toString() ?? 'Not provided';
            final phone =
                booking['patient_phone']?.toString() ?? 'Not provided';
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: _surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isEmergency
                            ? Icons.warning_amber_rounded
                            : Icons.local_hospital_rounded,
                        color: isEmergency ? Colors.red.shade700 : blue,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          patient,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                      ),
                      Text(
                        stageLabel,
                        style: TextStyle(
                          color: pending ? Colors.orange.shade800 : green,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  if (isEmergency) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sos_rounded,
                            size: 17,
                            color: Color(0xFFB91C1C),
                          ),
                          SizedBox(width: 7),
                          Text(
                            'SOS EMERGENCY',
                            style: TextStyle(
                              color: Color(0xFFB91C1C),
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text('Pickup: $pickup'),
                  const SizedBox(height: 5),
                  Text('Destination: $destination'),
                  const SizedBox(height: 5),
                  Text('Guardian contact: $phone'),
                  const SizedBox(height: 5),
                  Text(
                    'Age: ${booking['patient_age'] ?? '—'}  •  Emergency: ${booking['emergency_type'] ?? '—'}',
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Fare: ৳${booking['fare'] ?? '—'}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: blue,
                    ),
                  ),
                  if (['accepted', 'arrived', 'in_progress'].contains(status) &&
                      booking['id'] is num) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => QuickMessageScreen(
                              bookingId: (booking['id'] as num).toInt(),
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                        label: const Text('Message Patient / Guardian'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: blue,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                  if (nextLabel != null) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _requestActionBusy
                            ? null
                            : () => _advanceTrip(booking),
                        icon: Icon(
                          status == 'in_progress'
                              ? Icons.check_circle_outline
                              : status == 'arrived'
                              ? Icons.play_arrow_rounded
                              : Icons.location_on_outlined,
                        ),
                        label: Text(nextLabel),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: blue,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                  if (pending) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _requestActionBusy
                                ? null
                                : () => _respondToRequest(booking, false),
                            child: const Text('Reject'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed:
                                _requestActionBusy ||
                                    _ambulance?['status'] != 'available'
                                ? null
                                : () => _respondToRequest(booking, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: blue,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Accept'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  void _notice(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _logout() async {
    if (_busy) return;
    if (_ambulance?['status'] == 'busy') {
      _notice(
        'Finish the active trip before logging out; GPS tracking needs this dashboard open.',
      );
      return;
    }
    if (_online) {
      await _setOnline(false);
      if (_online) return;
    }
    await _db.auth.signOut();
  }

  Future<void> _editDriverProfile() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const EditDriverProfileScreen()),
    );

    if (result == true && mounted) {
      final user = _db.auth.currentUser;

      if (user == null) return;

      final updatedProfile = await _db
          .from('profiles')
          .select('name,email,phone,role,avatar_url')
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;

      setState(() {
        _profile = updatedProfile;
      });
    }
  }

  void _openProfile() {
    final user = _db.auth.currentUser;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (profileContext) => Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: navy,
            title: const Text(
              'My Profile',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 650),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [navy, Color(0xFF2457AE)],
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 38,
                          backgroundColor: Colors.white,
                          backgroundImage:
                              (_profile?['avatar_url'] != null &&
                                  _profile!['avatar_url'].toString().isNotEmpty)
                              ? NetworkImage(_profile!['avatar_url'].toString())
                              : null,
                          child:
                              (_profile?['avatar_url'] == null ||
                                  _profile!['avatar_url'].toString().isEmpty)
                              ? const Icon(
                                  Icons.person_rounded,
                                  size: 42,
                                  color: blue,
                                )
                              : null,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          (_profile?['name']?.toString().trim().isNotEmpty ==
                                  true
                              ? _profile!['name'].toString()
                              : 'MediRide Driver'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          user?.email ?? '',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFD8E5FF),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Approved Driver',
                          style: TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 15),

                        OutlinedButton.icon(
                          onPressed: _editDriverProfile,
                          icon: const Icon(Icons.edit, size: 18),
                          label: const Text('Edit Profile'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _sectionLabel('Personal information'),
                  _infoTile(
                    Icons.person_outline,
                    'Full name',
                    _profile?['name']?.toString() ?? 'Not provided',
                  ),
                  _infoTile(
                    Icons.email_outlined,
                    'Email',
                    _profile?['email']?.toString() ??
                        user?.email ??
                        'Not provided',
                  ),
                  _infoTile(
                    Icons.phone_outlined,
                    'Phone',
                    _profile?['phone']?.toString() ?? 'Not provided',
                  ),
                  const SizedBox(height: 14),
                  _sectionLabel('Assigned ambulance'),
                  _infoTile(
                    Icons.local_shipping_outlined,
                    'Ambulance type',
                    _ambulance?['type']?.toString() ?? 'Not assigned',
                  ),
                  _infoTile(
                    Icons.confirmation_number_outlined,
                    'Vehicle number',
                    _ambulance?['vehicle_number']?.toString() ?? 'Not assigned',
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              // Pop the profile before sign out to avoid leaving a protected route on screen.
                              Navigator.of(profileContext).pop();
                              await _logout();
                            },
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text(
                        'Log out',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                        side: BorderSide(color: Colors.red.shade200),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  BoxDecoration get _surface => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFFE8EDF5)),
    boxShadow: const [
      BoxShadow(color: Color(0x080F2F5F), blurRadius: 16, offset: Offset(0, 5)),
    ],
  );

  Widget _sectionLabel(String title, {String? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: navy,
            ),
          ),
        ),
        if (trailing != null)
          Flexible(
            child: Text(
              trailing,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
            ),
          ),
      ],
    ),
  );

  Widget _infoTile(
    IconData icon,
    String title,
    String subtitle, {
    Widget? trailing,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: _surface,
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFEFF5FF),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: blue),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: navy,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Colors.blueGrey,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final user = _db.auth.currentUser;
    final point = _location ?? const LatLng(24.8949, 91.8687);
    final type = _ambulance?['type']?.toString() ?? 'Not assigned';
    final vehicle = _ambulance?['vehicle_number']?.toString() ?? '—';
    final price = _ambulance?['price']?.toString() ?? '—';
    final onTrip = _ambulance?['status'] == 'busy';
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: navy,
        titleSpacing: 18,
        title: const Row(
          children: [
            Icon(Icons.local_hospital_rounded, color: blue, size: 27),
            SizedBox(width: 10),
            Text(
              'MediRide',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
            SizedBox(width: 6),
            Text(
              'DRIVER',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Colors.blueGrey,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh GPS',
            onPressed: _gpsLoading ? null : _startLocation,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'My profile',
            onPressed: _openProfile,
            icon: const Icon(Icons.account_circle_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 30),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF102A52), Color(0xFF2457AE)],
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'DRIVER CONTROL CENTER',
                            style: TextStyle(
                              color: Color(0xFFBFD5FF),
                              fontSize: 11,
                              letterSpacing: 1.3,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Ready for your next trip?',
                            softWrap: true,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            _profile?['name']?.toString() ??
                                user?.email ??
                                'Driver',
                            style: const TextStyle(
                              color: Color(0xFFD8E5FF),
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 19),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: _online
                                      ? const Color(0xFFDCFCE7)
                                      : const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.circle,
                                      size: 9,
                                      color: _online ? green : Colors.blueGrey,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      onTrip
                                          ? 'ON TRIP'
                                          : (_online ? 'ONLINE' : 'OFFLINE'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: _online ? green : navy,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Approved driver',
                                  textAlign: TextAlign.end,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    _ratingSummaryCard(),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: _surface,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _ambulance?['status'] == 'busy'
                                      ? 'On trip — GPS tracking active'
                                      : (_online
                                            ? 'You are accepting requests'
                                            : 'You are currently offline'),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: navy,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _ambulance?['status'] == 'busy'
                                      ? 'Location continues syncing. New requests are paused until trip completion.'
                                      : (_online
                                            ? 'Your ambulance is visible on the patient map.'
                                            : 'Go online to appear on the patient map. Fresh GPS is required.'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.blueGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (_busy)
                            const SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(strokeWidth: 3),
                            )
                          else
                            Switch.adaptive(
                              value: _online,
                              onChanged:
                                  _ambulance == null ||
                                      _ambulance?['status'] == 'busy'
                                  ? null
                                  : _setOnline,
                              activeColor: green,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    _sectionLabel('My ambulance'),
                    if (_ambulance == null)
                      _infoTile(
                        Icons.warning_amber_rounded,
                        'No ambulance assigned',
                        'Your approved application has no ambulance record. Contact the admin.',
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: _surface,
                        child: Row(
                          children: [
                            Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF5FF),
                                borderRadius: BorderRadius.circular(17),
                              ),
                              child: const Icon(
                                Icons.airport_shuttle_rounded,
                                size: 32,
                                color: blue,
                              ),
                            ),
                            const SizedBox(width: 15),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$type Ambulance',
                                    style: const TextStyle(
                                      color: navy,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    'Vehicle $vehicle',
                                    style: const TextStyle(
                                      color: Colors.blueGrey,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    'Base fare  ৳$price',
                                    style: const TextStyle(
                                      color: blue,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 22),
                    _sectionLabel(
                      'Live location',
                      trailing: _gpsLoading
                          ? 'Updating GPS...'
                          : (_lastPosition == null
                                ? 'Waiting for GPS'
                                : 'GPS ready'),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: SizedBox(
                        height: 270,
                        child: FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: point,
                            initialZoom: 14,
                            onMapReady: () {
                              _mapReady = true;
                              if (_location != null)
                                _mapController.move(_location!, 15);
                            },
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.mediride.app',
                            ),
                            if (_location != null)
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: _location!,
                                    width: 50,
                                    height: 50,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Colors.black26,
                                            blurRadius: 8,
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.local_shipping_rounded,
                                        color: blue,
                                        size: 30,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            RichAttributionWidget(
                              attributions: [
                                TextSourceAttribution(
                                  'OpenStreetMap contributors',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _infoTile(
                      Icons.gps_fixed_rounded,
                      'GPS location',
                      _location == null
                          ? _locationStatus
                          : '${_location!.latitude.toStringAsFixed(5)}, ${_location!.longitude.toStringAsFixed(5)} • $_locationStatus',
                      trailing: IconButton(
                        tooltip: 'Refresh GPS',
                        icon: const Icon(Icons.my_location, color: blue),
                        onPressed: _gpsLoading ? null : _startLocation,
                      ),
                    ),
                    if (_lastSync != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Last synced: ${_lastSync!.hour.toString().padLeft(2, '0')}:${_lastSync!.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            color: Colors.blueGrey,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    _sectionLabel('Operations'),
                    _sectionLabel('Booking requests'),
                    _bookingRequests(),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const DriverTripHistoryScreen(),
                        ),
                      ),
                      child: _infoTile(
                        Icons.route_outlined,
                        'Trip history',
                        'View completed, rejected and cancelled trips.',
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: Colors.blueGrey,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'GPS sync works while this dashboard is running. Background tracking and automatic offline detection are not yet implemented.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.blueGrey,
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
