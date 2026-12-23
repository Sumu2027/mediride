
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SavedHospitalsScreen extends StatefulWidget {
  const SavedHospitalsScreen({super.key});

  @override
  State<SavedHospitalsScreen> createState() =>
      _SavedHospitalsScreenState();
}

class _SavedHospitalsScreenState
    extends State<SavedHospitalsScreen> {

  final supabase = Supabase.instance.client;

  final Color primaryBlue = const Color(0xFF2563EB);
  final Color navy = const Color(0xFF172554);

  List<Map<String, dynamic>> hospitals = [];

  bool isLoading = true;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadHospitals();
  }

  // ==========================================
  // LOAD SAVED HOSPITALS
  // ==========================================

  Future<void> _loadHospitals() async {
    final user = supabase.auth.currentUser;

    if (user == null) {
      setState(() {
        isLoading = false;
      });
      return;
    }

    try {
      final response = await supabase
          .from('saved_hospitals')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      if (!mounted) return;

      setState(() {
        hospitals = List<Map<String, dynamic>>.from(response);
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      _showMessage('Failed to load hospitals: $error');
    }
  }

  // ==========================================
  // ADD HOSPITAL DIALOG
  // ==========================================

  void _showAddHospitalDialog() {
    final nameController = TextEditingController();
    final addressController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),

          title: const Text(
            'Add Hospital',
            style: TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),

          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [

                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: 'Hospital Name',
                    hintText: 'Enter hospital name',
                    prefixIcon: const Icon(Icons.local_hospital),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),

                const SizedBox(height: 15),

                TextField(
                  controller: addressController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Hospital Address',
                    hintText: 'Enter hospital address',
                    prefixIcon: const Icon(Icons.location_on),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),

          actions: [

            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                nameController.dispose();
                addressController.dispose();
              },
              child: const Text('Cancel'),
            ),

            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryBlue,
                foregroundColor: Colors.white,
              ),

              onPressed: () async {
                final name = nameController.text.trim();
                final address = addressController.text.trim();

                if (name.isEmpty || address.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Please enter hospital name and address.',
                      ),
                    ),
                  );
                  return;
                }

                Navigator.pop(dialogContext);

                await _addHospital(name, address);

                nameController.dispose();
                addressController.dispose();
              },

              child: const Text('Save Hospital'),
            ),
          ],
        );
      },
    );
  }

  // ==========================================
  // SAVE HOSPITAL TO SUPABASE
  // ==========================================

  Future<void> _addHospital(
    String hospitalName,
    String hospitalAddress,
  ) async {

    final user = supabase.auth.currentUser;

    if (user == null) {
      _showMessage('Please login first.');
      return;
    }

    if (isSaving) return;

    setState(() {
      isSaving = true;
    });

    try {

      await supabase.from('saved_hospitals').insert({
        'user_id': user.id,
        'hospital_name': hospitalName,
        'hospital_address': hospitalAddress,
      });

      if (!mounted) return;

      _showMessage('Hospital saved successfully!');

      await _loadHospitals();

    } catch (error) {

      if (!mounted) return;

      final errorText = error.toString();

      if (errorText.contains('23505')) {
        _showMessage('This hospital is already saved.');
      } else {
        _showMessage('Failed to save hospital: $error');
      }

    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // ==========================================
  // DELETE HOSPITAL
  // ==========================================

  Future<void> _deleteHospital(
    String hospitalId,
  ) async {

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Remove Hospital?'),

          content: const Text(
            'Are you sure you want to remove this hospital from your saved list?',
          ),

          actions: [

            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),

            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),

              onPressed: () {
                Navigator.pop(dialogContext, true);
              },

              child: const Text('Remove'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {

      final user = supabase.auth.currentUser;

      if (user == null) return;

      await supabase
          .from('saved_hospitals')
          .delete()
          .eq('id', hospitalId)
          .eq('user_id', user.id);

      if (!mounted) return;

      _showMessage('Hospital removed successfully.');

      await _loadHospitals();

    } catch (error) {

      if (!mounted) return;

      _showMessage('Failed to remove hospital: $error');
    }
  }

  // ==========================================
  // SNACKBAR MESSAGE
  // ==========================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ==========================================
  // HOSPITAL CARD
  // ==========================================

  Widget _buildHospitalCard(Map<String, dynamic> hospital) {

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 14),

      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),

      child: Padding(
        padding: const EdgeInsets.all(16),

        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            Container(
              height: 52,
              width: 52,

              decoration: BoxDecoration(
                color: primaryBlue.withOpacity(0.10),
                borderRadius: BorderRadius.circular(14),
              ),

              child: Icon(
                Icons.local_hospital_rounded,
                color: primaryBlue,
                size: 29,
              ),
            ),

            const SizedBox(width: 13),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [

                  Text(
                    hospital['hospital_name'] ?? '',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),

                  const SizedBox(height: 7),

                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [

                      Icon(
                        Icons.location_on_outlined,
                        size: 17,
                        color: Colors.grey.shade600,
                      ),

                      const SizedBox(width: 4),

                      Expanded(
                        child: Text(
                          hospital['hospital_address'] ?? '',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            IconButton(
              tooltip: 'Remove hospital',
              onPressed: () {
                _deleteHospital(
                  hospital['id'].toString(),
                );
              },

              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.red,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // EMPTY STATE
  // ==========================================

  Widget _buildEmptyState() {

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),

        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [

            Icon(
              Icons.local_hospital_outlined,
              size: 85,
              color: Colors.grey.shade400,
            ),

            const SizedBox(height: 18),

            Text(
              'No Saved Hospitals',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              'Add your favourite hospitals here for quick access.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 14,
              ),
            ),

            const SizedBox(height: 22),

            ElevatedButton.icon(
              onPressed: _showAddHospitalDialog,

              icon: const Icon(Icons.add),

              label: const Text('Add Hospital'),

              style: ElevatedButton.styleFrom(
                backgroundColor: primaryBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 13,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // MAIN UI
  // ==========================================

  @override
  Widget build(BuildContext context) {

    return Scaffold(

      backgroundColor: const Color(0xFFF5F7FB),

      appBar: AppBar(
        title: const Text(
          'Saved Hospitals',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),

        backgroundColor: navy,
        foregroundColor: Colors.white,
        elevation: 0,

        actions: [

          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadHospitals,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: isSaving ? null : _showAddHospitalDialog,

        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,

        icon: const Icon(Icons.add),

        label: const Text('Add Hospital'),
      ),

      body: isLoading

          ? Center(
              child: CircularProgressIndicator(
                color: primaryBlue,
              ),
            )

          : hospitals.isEmpty

              ? _buildEmptyState()

              : RefreshIndicator(
                  onRefresh: _loadHospitals,

                  child: ListView(
                    padding: const EdgeInsets.all(16),

                    children: [

                      Text(
                        'Your Favourite Hospitals',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: navy,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        '${hospitals.length} saved hospital(s)',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                        ),
                      ),

                      const SizedBox(height: 18),

                      ...hospitals.map(
                        (hospital) => _buildHospitalCard(hospital),
                      ),

                      const SizedBox(height: 75),
                    ],
                  ),
                ),
    );
  }
}
