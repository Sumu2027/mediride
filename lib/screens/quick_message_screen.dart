import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class QuickMessageScreen extends StatefulWidget {
  final int bookingId;
  const QuickMessageScreen({super.key, required this.bookingId});

  @override
  State<QuickMessageScreen> createState() => _QuickMessageScreenState();
}

class _QuickMessageScreenState extends State<QuickMessageScreen> {
  static const blue = Color(0xFF2563EB);
  static const navy = Color(0xFF0F2F5F);
  final _db = Supabase.instance.client;
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  Stream<List<Map<String, dynamic>>>? _messages;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String _status = '';
  String _counterpart = 'Booking conversation';
  String? _uid;

  bool get _canSend => ['accepted', 'arrived', 'in_progress'].contains(_status);

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final user = _db.auth.currentUser;
      if (user == null) throw Exception('Please sign in first.');
      _uid = user.id;
      final booking = await _db
          .from('bookings')
          .select('id,user_id,driver_id,status,patient_name')
          .eq('id', widget.bookingId)
          .maybeSingle();
      if (booking == null ||
          (booking['user_id'] != user.id && booking['driver_id'] != user.id)) {
        throw Exception('This booking is not accessible to your account.');
      }
      if (!mounted) return;
      setState(() {
        _status = (booking['status'] ?? '').toString().toLowerCase();
        _counterpart = booking['driver_id'] == user.id
            ? 'Patient / Guardian'
            : 'Assigned Driver';
        _messages = _db
            .from('booking_messages')
            .stream(primaryKey: ['id'])
            .eq('booking_id', widget.bookingId)
            .order('created_at', ascending: true);
        _loading = false;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString();
          _loading = false;
        });
    }
  }

  Future<void> _refreshStatus() async {
    final row = await _db
        .from('bookings')
        .select('status')
        .eq('id', widget.bookingId)
        .maybeSingle();
    if (mounted && row != null) {
      setState(() => _status = (row['status'] ?? '').toString().toLowerCase());
    }
  }

  Future<void> _send([String? quickText]) async {
    final message = (quickText ?? _controller.text).trim();
    if (_sending || message.isEmpty || message.length > 500 || _uid == null)
      return;
    setState(() => _sending = true);
    try {
      await _refreshStatus();
      if (!_canSend)
        throw Exception('Messages are allowed only during an active trip.');
      await _db.from('booking_messages').insert({
        'booking_id': widget.bookingId,
        'sender_id': _uid,
        'message': message,
      });
      if (quickText == null) _controller.clear();
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(_scroll.position.maxScrollExtent,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut);
          }
        });
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Message not sent: $e')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _time(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: navy,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Booking #${widget.bookingId}',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          Text(_counterpart,
              style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
        ]),
        actions: [
          IconButton(
              onPressed: () async {
                try {
                  await _refreshStatus();
                } catch (_) {}
              },
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Refresh trip status')
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center)))
              : Column(children: [
                  Expanded(
                      child: StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _messages,
                    builder: (context, snapshot) {
                      if (snapshot.hasError)
                        return Center(
                            child: Text(
                                'Could not load messages: ${snapshot.error}',
                                textAlign: TextAlign.center));
                      if (!snapshot.hasData)
                        return const Center(child: CircularProgressIndicator());
                      final messages = snapshot.data!;
                      if (messages.isEmpty)
                        return const Center(
                            child: Text(
                                'No messages yet. Start a conversation.',
                                style: TextStyle(color: Colors.blueGrey)));
                      return ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(16),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final item = messages[index];
                          final mine = item['sender_id'] == _uid;
                          return Align(
                            alignment: mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 310),
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 13, vertical: 10),
                              decoration: BoxDecoration(
                                color: mine ? blue : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item['message']?.toString() ?? '',
                                        style: TextStyle(
                                            color: mine ? Colors.white : navy,
                                            fontSize: 14)),
                                    const SizedBox(height: 4),
                                    Text(
                                        '${mine ? 'You' : _counterpart} • ${_time(item['created_at'])}',
                                        style: TextStyle(
                                            fontSize: 10,
                                            color: mine
                                                ? Colors.white70
                                                : Colors.blueGrey)),
                                  ]),
                            ),
                          );
                        },
                      );
                    },
                  )),
                  if (_canSend) ...[
                    SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            'I am on my way',
                            'I have arrived',
                            'Please wait 2 minutes',
                            'Please call me',
                          ]
                              .map((text) => Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ActionChip(
                                        label: Text(text),
                                        onPressed: _sending
                                            ? null
                                            : () => _send(text)),
                                  ))
                              .toList(),
                        )),
                    SafeArea(
                        top: false,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                          color: Colors.white,
                          child: Row(children: [
                            Expanded(
                                child: TextField(
                              controller: _controller,
                              maxLength: 500,
                              maxLines: 3,
                              minLines: 1,
                              decoration: const InputDecoration(
                                hintText: 'Type a message...',
                                counterText: '',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            )),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              onPressed: _sending ? null : () => _send(),
                              icon: _sending
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white))
                                  : const Icon(Icons.send_rounded),
                            ),
                          ]),
                        )),
                  ] else
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                          'Messages are read-only for booking status: $_status',
                          style: const TextStyle(color: Colors.blueGrey)),
                    ),
                ]),
    );
  }
}
