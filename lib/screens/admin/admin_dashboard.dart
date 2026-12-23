import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final db = Supabase.instance.client;

  int selected = 0;
  bool loading = true;
  String? error;

  List<Map<String, dynamic>> profiles = [];
  List<Map<String, dynamic>> applications = [];
  List<Map<String, dynamic>> ambulances = [];
  List<Map<String, dynamic>> bookings = [];
  List<Map<String, dynamic>> ratings = [];

  static const navy = Color(0xFF14213D);
  static const primary = Color(0xFF2563EB);
  static const background = Color(0xFFF4F7FC);
  static const textDark = Color(0xFF172B4D);
  static const muted = Color(0xFF718096);

  final titles = const [
    'Dashboard',
    'Driver Applications',
    'Manage Patients',
    'Manage Drivers',
    'Manage Ambulances',
    'Manage Bookings',
    'Settings',
  ];

  final menuItems = const [
    (Icons.dashboard_rounded, 'Dashboard'),
    (Icons.assignment_ind_rounded, 'Driver Applications'),
    (Icons.people_alt_rounded, 'Manage Patients'),
    (Icons.badge_rounded, 'Manage Drivers'),
    (Icons.local_shipping_rounded, 'Manage Ambulances'),
    (Icons.calendar_month_rounded, 'Manage Bookings'),
    (Icons.settings_rounded, 'Settings'),
  ];

  List<Map<String, dynamic>> get mediusers =>
      profiles.where((p) => p['role'] == 'mediuser').toList();

  List<Map<String, dynamic>> get drivers =>
      profiles.where((p) => p['role'] == 'driver').toList();

  double averageRatingForDriver(String driverId) {
    final driverRatings = ratings
        .where((r) => r['driver_id']?.toString() == driverId)
        .toList();

    if (driverRatings.isEmpty) return 0;

    final total = driverRatings.fold<double>(
      0,
      (sum, r) => sum + ((r['rating'] as num?)?.toDouble() ?? 0),
    );

    return total / driverRatings.length;
  }

  int totalReviewsForDriver(String driverId) {
    return ratings.where((r) => r['driver_id']?.toString() == driverId).length;
  }

  @override
  void initState() {
    super.initState();
    refreshData();
  }

  Future<void> refreshData() async {
    if (!mounted) return;

    setState(() {
      loading = true;
      error = null;
    });

    try {
      final result = await Future.wait([
        db.from('profiles').select('id,name,email,phone,role,created_at'),
        db
            .from('driver_applications')
            .select(
              'id,user_id,license_number,nid_number,vehicle_number,ambulance_type,status,created_at',
            ),
        db
            .from('ambulances')
            .select('id,driver_id,type,vehicle_number,price,status'),
        db.from('bookings').select(),
        db
            .from('ratings')
            .select(
              'id,booking_id,user_id,driver_id,rating,comment,created_at',
            ),
      ]);

      profiles = List<Map<String, dynamic>>.from(result[0]);
      applications = List<Map<String, dynamic>>.from(result[1]);
      ambulances = List<Map<String, dynamic>>.from(result[2]);
      bookings = List<Map<String, dynamic>>.from(result[3]);
      ratings = List<Map<String, dynamic>>.from(result[4]);

      for (final a in applications) {
        final matches = profiles.where(
          (p) => p['id'].toString() == a['user_id'].toString(),
        );
        if (matches.isNotEmpty) {
          a['profile'] = matches.first;
        }
      }

      for (final b in bookings) {
        final matches = profiles.where(
          (p) => p['id'].toString() == b['user_id'].toString(),
        );
        if (matches.isNotEmpty) {
          b['mediuser_profile'] = matches.first;
        }
      }
    } catch (e) {
      error = e.toString();
    }

    if (mounted) {
      setState(() => loading = false);
    }
  }

  void message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  Future<void> logout() async {
    try {
      await db.auth.signOut();
    } catch (e) {
      message('Logout failed: $e');
    }
  }

  Future<void> reviewApplication(
    Map<String, dynamic> application,
    String status,
  ) async {
    try {
      await db.rpc(
        'review_driver_application',
        params: {'p_application_id': application['id'], 'p_status': status},
      );

      if (!mounted) return;
      message('Application $status successfully.');
      await refreshData();
    } catch (e) {
      if (!mounted) return;
      message('Application update failed: $e');
    }
  }

  Future<void> saveAmbulance({
    dynamic id,
    required String vehicle,
    required String type,
    required String price,
    required String status,
    required String driverId,
  }) async {
    final parsedPrice = double.tryParse(price.trim());

    if (vehicle.trim().isEmpty) {
      message('Vehicle number is required.');
      return;
    }

    if (parsedPrice == null || parsedPrice < 0) {
      message('Please enter a valid ambulance price.');
      return;
    }

    try {
      final data = {
        'vehicle_number': vehicle.trim(),
        'type': type,
        'price': parsedPrice,
        'status': status,
        'driver_id': driverId.trim().isEmpty ? null : driverId.trim(),
      };

      if (id == null) {
        await db.from('ambulances').insert(data);
      } else {
        await db.from('ambulances').update(data).eq('id', id);
      }

      if (!mounted) return;
      message('Ambulance saved successfully.');
      await refreshData();
    } catch (e) {
      if (!mounted) return;
      message('Could not save ambulance: $e');
    }
  }

  Future<void> removeAmbulance(dynamic id) async {
    try {
      await db.from('ambulances').delete().eq('id', id);

      if (!mounted) return;
      message('Ambulance deleted successfully.');
      await refreshData();
    } catch (e) {
      if (!mounted) return;
      message('Delete failed: $e');
    }
  }

  Future<void> changeBookingStatus(dynamic id, String status) async {
    try {
      await db.from('bookings').update({'status': status}).eq('id', id);

      if (!mounted) return;
      message('Booking status updated.');
      await refreshData();
    } catch (e) {
      if (!mounted) return;
      message('Booking update failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      backgroundColor: background,
      drawer: wide ? null : Drawer(child: sidebar()),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: navy,
        elevation: 0,
        surfaceTintColor: Colors.white,
        titleSpacing: 8,
        title: Text(
          titles[selected],
          style: const TextStyle(
            color: navy,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh data',
            onPressed: loading ? null : refreshData,
            icon: const Icon(Icons.refresh_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16, left: 4),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFFEAF1FF),
              child: const Icon(
                Icons.admin_panel_settings_rounded,
                color: primary,
                size: 21,
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE9EEF5)),
        ),
      ),
      body: Row(
        children: [
          if (wide) SizedBox(width: 255, child: sidebar()),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator(color: primary))
                : error != null
                ? errorView()
                : page(),
          ),
        ],
      ),
    );
  }

  Widget sidebar() {
    return Container(
      decoration: const BoxDecoration(
        color: navy,
        border: Border(right: BorderSide(color: Color(0xFF263653))),
      ),
      child: Column(
        children: [
          const SizedBox(height: 30),

          // MediRide logo
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                height: 43,
                width: 43,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.local_hospital_rounded,
                  color: primary,
                  size: 27,
                ),
              ),
              const SizedBox(width: 11),
              const Text(
                'MediRide',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .3,
                ),
              ),
            ],
          ),

          const SizedBox(height: 9),
          const Text(
            'ADMINISTRATION PANEL',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),

          const SizedBox(height: 35),

          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              itemCount: menuItems.length,
              itemBuilder: (context, i) {
                final active = selected == i;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() => selected = i);

                      if (MediaQuery.of(context).size.width < 900) {
                        Navigator.pop(context);
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: active ? primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            menuItems[i].$1,
                            color: active ? Colors.white : Colors.white70,
                            size: 21,
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Text(
                              menuItems[i].$2,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (active)
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          Container(
            margin: const EdgeInsets.symmetric(horizontal: 17),
            height: 1,
            color: Colors.white24,
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(13, 12, 13, 15),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: logout,
              child: const Padding(
                padding: EdgeInsets.all(13),
                child: Row(
                  children: [
                    Icon(
                      Icons.logout_rounded,
                      color: Color(0xFFFF8B8B),
                      size: 21,
                    ),
                    SizedBox(width: 13),
                    Text(
                      'Logout',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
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

  Widget page() {
    switch (selected) {
      case 0:
        return dashboard();
      case 1:
        return applicationsPage();
      case 2:
        return profilesPage('Patients', mediusers);
      case 3:
        return profilesPage('Drivers', drivers);
      case 4:
        return ambulancesPage();
      case 5:
        return bookingsPage();
      case 6:
        return settingsPage();
      default:
        return dashboard();
    }
  }

  Widget errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: Colors.redAccent,
              size: 55,
            ),
            const SizedBox(height: 15),
            const Text(
              'Unable to load dashboard data',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(
              error ?? 'Unknown error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: refreshData,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- DASHBOARD ----------------

  Widget dashboard() {
    final pending = applications
        .where((a) => a['status'].toString().toLowerCase() == 'pending')
        .toList();

    final recent = [...bookings]
      ..sort(
        (a, b) => (b['created_at'] ?? '').toString().compareTo(
          (a['created_at'] ?? '').toString(),
        ),
      );

    return RefreshIndicator(
      onRefresh: refreshData,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Welcome back, Admin! 👋',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w900,
              color: navy,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Here is an overview of your MediRide platform.',
            style: TextStyle(color: muted, fontSize: 14),
          ),

          const SizedBox(height: 25),

          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1050
                  ? 4
                  : constraints.maxWidth >= 560
                  ? 2
                  : 1;

              final stats = [
                (
                  'Total Patients',
                  mediusers.length,
                  Icons.people_alt_rounded,
                  const Color(0xFF2563EB),
                  'Registered users',
                ),
                (
                  'Total Drivers',
                  drivers.length,
                  Icons.badge_rounded,
                  const Color(0xFF0D9488),
                  'Approved drivers',
                ),
                (
                  'Total Ambulances',
                  ambulances.length,
                  Icons.local_shipping_rounded,
                  const Color(0xFFD97706),
                  'Registered vehicles',
                ),
                (
                  'Total Bookings',
                  bookings.length,
                  Icons.calendar_month_rounded,
                  const Color(0xFF7C3AED),
                  'All reservations',
                ),
              ];

              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: columns == 1 ? 3.4 : 1.55,
                children: stats
                    .map((s) => statCard(s.$1, s.$2, s.$3, s.$4, s.$5))
                    .toList(),
              );
            },
          ),

          const SizedBox(height: 28),

          sectionTitle(
            'Pending Driver Applications',
            'Review new driver requests',
            () => setState(() => selected = 1),
          ),

          const SizedBox(height: 12),

          if (pending.isEmpty)
            emptyCard(
              Icons.check_circle_outline_rounded,
              'All caught up!',
              'There are no pending driver applications.',
            )
          else
            ...pending.take(5).map((a) {
              final p = a['profile'] as Map<String, dynamic>?;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: whiteDecoration(),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 7,
                  ),
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFEAF1FF),
                    child: Icon(Icons.person_rounded, color: primary),
                  ),
                  title: Text(
                    p?['name']?.toString() ?? 'Driver applicant',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: textDark,
                    ),
                  ),
                  subtitle: Text(
                    '${a['vehicle_number'] ?? 'No vehicle'} • ${a['ambulance_type'] ?? 'N/A'}',
                    style: const TextStyle(color: muted),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: muted,
                  ),
                  onTap: () => setState(() => selected = 1),
                ),
              );
            }),

          const SizedBox(height: 23),

          sectionTitle(
            'Recent Bookings',
            'Latest booking activity',
            () => setState(() => selected = 5),
          ),

          const SizedBox(height: 12),
          bookingTable(recent.take(6).toList()),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget statCard(
    String title,
    int value,
    IconData icon,
    Color color,
    String subtitle,
  ) {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: whiteDecoration(),
      child: Row(
        children: [
          Container(
            height: 52,
            width: 52,
            decoration: BoxDecoration(
              color: color.withOpacity(.11),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value.toString(),
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                    color: navy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: textDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: muted, fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget sectionTitle(String title, String subtitle, VoidCallback onTap) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: navy,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: onTap,
          child: const Text(
            'View all',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget emptyCard(IconData icon, String title, String subtitle) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: whiteDecoration(),
      child: Column(
        children: [
          Icon(icon, color: primary, size: 35),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, color: navy),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // ---------------- COMMON PAGE LAYOUT ----------------

  Widget pageList(
    String title,
    String subtitle,
    List<Widget> children, {
    Widget? action,
  }) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: navy,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (action != null) action,
          ],
        ),
        const SizedBox(height: 23),
        ...children,
      ],
    );
  }

  // ---------------- DRIVER APPLICATIONS ----------------

  Widget applicationsPage() {
    return pageList(
      'Driver Applications',
      'Review and manage driver registration requests.',
      applications.isEmpty
          ? [
              emptyCard(
                Icons.assignment_outlined,
                'No applications',
                'No driver applications have been submitted yet.',
              ),
            ]
          : applications.map((a) {
              final p = a['profile'] as Map<String, dynamic>?;
              final status = a['status']?.toString() ?? 'pending';
              final isPending = status.toLowerCase() == 'pending';

              return Container(
                margin: const EdgeInsets.only(bottom: 15),
                padding: const EdgeInsets.all(19),
                decoration: whiteDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          radius: 23,
                          backgroundColor: Color(0xFFEAF1FF),
                          child: Icon(Icons.person_rounded, color: primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p?['name']?.toString() ?? 'Unknown applicant',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: navy,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                p?['email']?.toString() ?? '',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        statusChip(status),
                      ],
                    ),
                    const Divider(height: 28),
                    detail('Phone', p?['phone']),
                    detail('License', a['license_number']),
                    detail('NID', a['nid_number']),
                    detail('Vehicle', a['vehicle_number']),
                    detail('Ambulance type', a['ambulance_type']),
                    detail('Submitted', dateText(a['created_at'])),
                    if (isPending) ...[
                      const SizedBox(height: 17),
                      Wrap(
                        spacing: 10,
                        runSpacing: 9,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => reviewApplication(a, 'approved'),
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const Text('Approve'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF059669),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 17,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => reviewApplication(a, 'rejected'),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            label: const Text('Reject'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 17,
                                vertical: 12,
                              ),
                              side: const BorderSide(color: Colors.redAccent),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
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
  }

  // ---------------- PATIENTS & DRIVERS ----------------

  Widget profilesPage(String title, List<Map<String, dynamic>> rows) {
    return pageList(
      'Manage $title',
      'View registered ${title.toLowerCase()} and their information.',
      [
        if (rows.isEmpty)
          emptyCard(
            Icons.people_outline_rounded,
            'No $title found',
            'Registered $title will appear here.',
          )
        else
          dataCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 5, 8, 14),
                  child: Text(
                    '${rows.length} registered ${title.toLowerCase()}',
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(
                      const Color(0xFFF1F5FB),
                    ),
                    headingTextStyle: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                    dataTextStyle: const TextStyle(
                      color: textDark,
                      fontSize: 12,
                    ),
                    columnSpacing: 28,
                    horizontalMargin: 12,
                    columns: [
                      const DataColumn(label: Text('Name')),
                      const DataColumn(label: Text('Email')),
                      const DataColumn(label: Text('Phone')),

                      if (title == 'Drivers') ...[
                        const DataColumn(label: Text('Rating')),
                        const DataColumn(label: Text('Reviews')),
                      ],

                      const DataColumn(label: Text('Created')),
                    ],
                    rows: rows.map((p) {
                      return DataRow(
                        cells: [
                          DataCell(Text(p['name']?.toString() ?? 'N/A')),
                          DataCell(Text(p['email']?.toString() ?? 'N/A')),
                          DataCell(Text(p['phone']?.toString() ?? 'N/A')),
                          if (title == 'Drivers') ...[
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    color: Color(0xFFF59E0B),
                                    size: 17,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    averageRatingForDriver(
                                      p['id'].toString(),
                                    ).toStringAsFixed(1),
                                  ),
                                ],
                              ),
                            ),

                            DataCell(
                              Text(
                                totalReviewsForDriver(
                                  p['id'].toString(),
                                ).toString(),
                              ),
                            ),
                          ],
                          DataCell(Text(dateText(p['created_at']))),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ---------------- AMBULANCES ----------------

  Widget ambulancesPage() {
    return pageList(
      'Manage Ambulances',
      'Add ambulances and assign them to approved drivers.',
      [
        if (ambulances.isEmpty)
          emptyCard(
            Icons.local_shipping_outlined,
            'No ambulances yet',
            'Add your first ambulance using the button above.',
          )
        else
          dataCard(
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(
                  const Color(0xFFF1F5FB),
                ),
                headingTextStyle: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
                dataTextStyle: const TextStyle(color: textDark, fontSize: 12),
                columnSpacing: 24,
                columns: const [
                  DataColumn(label: Text('Vehicle')),
                  DataColumn(label: Text('Type')),
                  DataColumn(label: Text('Price')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Driver UUID')),
                  DataColumn(label: Text('Actions')),
                ],
                rows: ambulances.map((a) {
                  return DataRow(
                    cells: [
                      DataCell(Text(a['vehicle_number']?.toString() ?? '')),
                      DataCell(Text(a['type']?.toString() ?? '')),
                      DataCell(Text('৳${a['price']?.toString() ?? '0'}')),
                      DataCell(statusChip(a['status']?.toString() ?? '')),
                      DataCell(
                        SizedBox(
                          width: 125,
                          child: Text(
                            a['driver_id']?.toString() ?? 'Unassigned',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      DataCell(
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Edit ambulance',
                              icon: const Icon(
                                Icons.edit_rounded,
                                color: primary,
                                size: 20,
                              ),
                              onPressed: () => ambulanceDialog(a),
                            ),
                            IconButton(
                              tooltip: 'Delete ambulance',
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: Colors.redAccent,
                                size: 20,
                              ),
                              onPressed: () => confirmDelete(a['id']),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
      ],
      action: ElevatedButton.icon(
        onPressed: () => ambulanceDialog(),
        icon: const Icon(Icons.add_rounded, size: 19),
        label: const Text('Add Ambulance'),
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
      ),
    );
  }

  void ambulanceDialog([Map<String, dynamic>? item]) {
    final vehicle = TextEditingController(
      text: item?['vehicle_number']?.toString() ?? '',
    );
    final price = TextEditingController(text: item?['price']?.toString() ?? '');
    final driver = TextEditingController(
      text: item?['driver_id']?.toString() ?? '',
    );

    String type = item?['type']?.toString() ?? 'Basic';
    String status = item?['status']?.toString() ?? 'available';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            item == null ? 'Add New Ambulance' : 'Edit Ambulance',
            style: const TextStyle(color: navy, fontWeight: FontWeight.w900),
          ),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: vehicle,
                    decoration: inputDecoration(
                      'Vehicle Number',
                      Icons.directions_car_rounded,
                    ),
                  ),
                  const SizedBox(height: 15),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: inputDecoration(
                      'Ambulance Type',
                      Icons.local_hospital_rounded,
                    ),
                    items: ['Basic', 'CCU', 'ICU']
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialog(() => type = v);
                    },
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: price,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: inputDecoration(
                      'Price (৳)',
                      Icons.payments_outlined,
                    ),
                  ),
                  const SizedBox(height: 15),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration: inputDecoration(
                      'Availability Status',
                      Icons.circle_outlined,
                    ),
                    items: ['available', 'busy', 'offline']
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text(v[0].toUpperCase() + v.substring(1)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialog(() => status = v);
                    },
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: driver,
                    decoration: inputDecoration(
                      'Driver UUID (optional)',
                      Icons.person_outline_rounded,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Leave Driver UUID empty if the ambulance is not assigned.',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 17),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final parsedPrice = double.tryParse(price.text.trim());

                if (vehicle.text.trim().isEmpty) {
                  message('Vehicle number is required.');
                  return;
                }

                if (parsedPrice == null || parsedPrice < 0) {
                  message('Enter a valid price.');
                  return;
                }

                Navigator.pop(dialogContext);

                saveAmbulance(
                  id: item?['id'],
                  vehicle: vehicle.text,
                  type: type,
                  price: price.text,
                  status: status,
                  driverId: driver.text,
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save Ambulance'),
            ),
          ],
        ),
      ),
    ).then((_) {
      vehicle.dispose();
      price.dispose();
      driver.dispose();
    });
  }

  Future<void> confirmDelete(dynamic id) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete ambulance?',
          style: TextStyle(color: navy, fontWeight: FontWeight.w900),
        ),
        content: const Text(
          'Are you sure you want to delete this ambulance? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (yes == true) {
      await removeAmbulance(id);
    }
  }

  // ---------------- BOOKINGS ----------------

  Widget bookingsPage() {
    final sorted = [...bookings]
      ..sort(
        (a, b) => (b['created_at'] ?? '').toString().compareTo(
          (a['created_at'] ?? '').toString(),
        ),
      );

    return pageList(
      'Manage Bookings',
      'Monitor bookings and update their current status.',
      [bookingTable(sorted)],
    );
  }

  Widget bookingTable(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return emptyCard(
        Icons.calendar_month_outlined,
        'No bookings available',
        'New ambulance bookings will appear here.',
      );
    }

    return dataCard(
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5FB)),
          headingTextStyle: const TextStyle(
            color: navy,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
          dataTextStyle: const TextStyle(color: textDark, fontSize: 12),
          columnSpacing: 22,
          columns: const [
            DataColumn(label: Text('ID')),
            DataColumn(label: Text('Patient')),
            DataColumn(label: Text('Emergency')),
            DataColumn(label: Text('Date')),
            DataColumn(label: Text('Fare')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Text('Update')),
          ],
          rows: rows.map((b) {
            final mediuser =
                b['mediuser_name'] ??
                (b['mediuser_profile'] as Map?)?['name'] ??
                'Patient';

            return DataRow(
              cells: [
                DataCell(
                  SizedBox(
                    width: 55,
                    child: Text(
                      b['id']?.toString() ?? '',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                DataCell(Text(mediuser.toString())),
                DataCell(Text(b['emergency_type']?.toString() ?? 'N/A')),
                DataCell(
                  Text(
                    b['booking_date']?.toString() ?? dateText(b['created_at']),
                  ),
                ),
                DataCell(Text('৳${b['fare']?.toString() ?? 'N/A'}')),
                DataCell(statusChip(b['status']?.toString() ?? '')),
                DataCell(
                  PopupMenuButton<String>(
                    tooltip: 'Update booking status',
                    onSelected: (v) => changeBookingStatus(b['id'], v),
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'pending', child: Text('Pending')),
                      PopupMenuItem(value: 'accepted', child: Text('Accepted')),
                      PopupMenuItem(
                        value: 'completed',
                        child: Text('Completed'),
                      ),
                      PopupMenuItem(
                        value: 'cancelled',
                        child: Text('Cancelled'),
                      ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF1FF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.more_horiz_rounded,
                        color: primary,
                      ),
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  // ---------------- SETTINGS ----------------

  Widget settingsPage() {
    final user = db.auth.currentUser;

    return pageList('Settings', 'Manage your administrator account.', [
      dataCard(
        Padding(
          padding: const EdgeInsets.all(9),
          child: Row(
            children: [
              Container(
                height: 55,
                width: 55,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF1FF),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.admin_panel_settings_rounded,
                  color: primary,
                  size: 30,
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MediRide Administrator',
                      style: TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      user?.email ?? 'No email available',
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              statusChip('Admin'),
            ],
          ),
        ),
      ),
      const SizedBox(height: 15),
      dataCard(
        const ListTile(
          contentPadding: EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          leading: Icon(Icons.lock_outline_rounded, color: primary),
          title: Text(
            'Change password',
            style: TextStyle(fontWeight: FontWeight.w800, color: navy),
          ),
          subtitle: Text(
            'Use the password reset option from the login screen.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ),
      ),
      const SizedBox(height: 15),
      dataCard(
        const ListTile(
          contentPadding: EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          leading: Icon(Icons.info_outline_rounded, color: primary),
          title: Text(
            'MediRide Admin Panel',
            style: TextStyle(fontWeight: FontWeight.w800, color: navy),
          ),
          subtitle: Text(
            'Manage users, drivers, ambulances and bookings from one place.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ),
      ),
      const SizedBox(height: 20),
      SizedBox(
        height: 48,
        child: ElevatedButton.icon(
          onPressed: logout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Logout from Admin Panel'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFFFEEEE),
            foregroundColor: Colors.redAccent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
        ),
      ),
    ]);
  }

  // ---------------- REUSABLE UI ----------------

  BoxDecoration whiteDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFEDF1F7)),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF14213D).withOpacity(.035),
          blurRadius: 15,
          offset: const Offset(0, 5),
        ),
      ],
    );
  }

  Widget dataCard(Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: whiteDecoration(),
      child: child,
    );
  }

  InputDecoration inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: primary, size: 20),
      filled: true,
      fillColor: const Color(0xFFF7F9FC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: primary, width: 1.5),
      ),
    );
  }

  Widget detail(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(
              label,
              style: const TextStyle(
                color: muted,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value?.toString() ?? 'Not provided',
              style: const TextStyle(
                color: textDark,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget statusChip(String status) {
    final s = status.toLowerCase();

    final Color color =
        ['approved', 'available', 'completed', 'accepted'].contains(s)
        ? const Color(0xFF059669)
        : ['rejected', 'cancelled', 'offline'].contains(s)
        ? const Color(0xFFDC2626)
        : const Color(0xFFD97706);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(.10),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        status.isEmpty ? 'Unknown' : status,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 10,
        ),
      ),
    );
  }

  String dateText(dynamic value) {
    if (value == null) return 'N/A';

    final date = DateTime.tryParse(value.toString());
    if (date == null) return value.toString();

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }
}
