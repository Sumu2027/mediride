
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DriverRatingScreen extends StatefulWidget {
  final int bookingId;
  final String driverId;
  final String driverName;
  final String vehicleNumber;

  const DriverRatingScreen({
    super.key,
    required this.bookingId,
    required this.driverId,
    this.driverName = 'Your Driver',
    this.vehicleNumber = '',
  });

  @override
  State<DriverRatingScreen> createState() =>
      _DriverRatingScreenState();
}

class _DriverRatingScreenState extends State<DriverRatingScreen> {
  final supabase = Supabase.instance.client;
  final TextEditingController _commentController =
      TextEditingController();

  int selectedRating = 0;
  bool loading = false;
  bool alreadyRated = false;

  @override
  void initState() {
    super.initState();
    _checkExistingRating();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  // Check whether this booking has already been rated
  Future<void> _checkExistingRating() async {
    try {
      final result = await supabase
          .from('ratings')
          .select('id')
          .eq('booking_id', widget.bookingId)
          .maybeSingle();

      if (!mounted) return;

      setState(() {
        alreadyRated = result != null;
      });
    } catch (e) {
      debugPrint('Rating check error: $e');
    }
  }

  // Submit driver rating
  Future<void> _submitRating() async {
    if (selectedRating == 0) {
      _showMessage('Please select a star rating.');
      return;
    }

    final user = supabase.auth.currentUser;

    if (user == null) {
      _showMessage('Please login again.');
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      // Check again to prevent duplicate ratings
      final existing = await supabase
          .from('ratings')
          .select('id')
          .eq('booking_id', widget.bookingId)
          .maybeSingle();

      if (existing != null) {
        if (!mounted) return;

        setState(() {
          alreadyRated = true;
          loading = false;
        });

        _showMessage('You have already rated this driver.');
        return;
      }

      await supabase.from('ratings').insert({
        'booking_id': widget.bookingId,
        'user_id': user.id,
        'driver_id': widget.driverId,
        'rating': selectedRating,
        'comment': _commentController.text.trim().isEmpty
            ? null
            : _commentController.text.trim(),
      });

      if (!mounted) return;

      setState(() {
        alreadyRated = true;
        loading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Thank you! Your review has been submitted.'),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      _showMessage('Unable to submit rating. Please try again.');
      debugPrint('Rating submission error: $e');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryBlue = Color(0xFF2563EB);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text(
          'Rate Your Driver',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SafeArea(
        child: alreadyRated
            ? _alreadyRatedView()
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(height: 20),

                    const CircleAvatar(
                      radius: 45,
                      backgroundColor: Color(0xFFDBEAFE),
                      child: Icon(
                        Icons.person,
                        size: 50,
                        color: primaryBlue,
                      ),
                    ),

                    const SizedBox(height: 16),

                    const Text(
                      'How was your ride?',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    const Text(
                      'Please rate your ambulance driver.',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 14,
                      ),
                    ),

                    const SizedBox(height: 25),

                    Card(
                      elevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Text(
                              widget.driverName,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            if (widget.vehicleNumber.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Vehicle: ${widget.vehicleNumber}',
                                style: const TextStyle(
                                  color: Colors.grey,
                                ),
                              ),
                            ],

                            const SizedBox(height: 20),

                            const Text(
                              'Tap to rate',
                              style: TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),

                            const SizedBox(height: 12),

                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.center,
                              children: List.generate(5, (index) {
                                final starNumber = index + 1;

                                return IconButton(
                                  onPressed: loading
                                      ? null
                                      : () {
                                          setState(() {
                                            selectedRating =
                                                starNumber;
                                          });
                                        },
                                  icon: Icon(
                                    starNumber <= selectedRating
                                        ? Icons.star
                                        : Icons.star_border,
                                    color: Colors.amber,
                                    size: 38,
                                  ),
                                );
                              }),
                            ),

                            Text(
                              selectedRating == 0
                                  ? 'No rating selected'
                                  : '$selectedRating out of 5 stars',
                              style: const TextStyle(
                                color: primaryBlue,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),

                    Align(
                      alignment: Alignment.centerLeft,
                      child: const Text(
                        'Write a Review (Optional)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    TextField(
                      controller: _commentController,
                      maxLines: 4,
                      maxLength: 500,
                      decoration: InputDecoration(
                        hintText:
                            'Share your experience with the driver...',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: loading ? null : _submitRating,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: loading
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Submit Review',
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
    );
  }

  Widget _alreadyRatedView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.check_circle,
              size: 75,
              color: Colors.green,
            ),
            const SizedBox(height: 18),
            const Text(
              'Already Rated!',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'You have already submitted a review for this trip.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 25),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Go Back'),
            ),
          ],
        ),
      ),
    );
  }
}
