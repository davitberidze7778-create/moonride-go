import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Passenger/driver safety centre. The SOS record is sent to Supabase first;
/// the emergency call to 112 remains available even if data service is offline.
class MoonrideSupportCenterPage extends StatefulWidget {
  const MoonrideSupportCenterPage({
    super.key,
    required this.userId,
    required this.role,
    this.activeRideId,
  });

  final String userId;
  final String role;
  final String? activeRideId;

  @override
  State<MoonrideSupportCenterPage> createState() =>
      _MoonrideSupportCenterPageState();
}

class _MoonrideSupportCenterPageState
    extends State<MoonrideSupportCenterPage> {
  final SupabaseClient _db = Supabase.instance.client;
  late final Stream<List<Map<String, dynamic>>> _tickets;

  @override
  void initState() {
    super.initState();
    _tickets = _db
        .from('go_support_tickets')
        .stream(primaryKey: ['id'])
        .eq('opened_by', widget.userId)
        .order('last_message_at', ascending: false)
        .limit(50);
  }

  void _message(String value, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor:
            error ? MoonrideColors.danger : MoonrideColors.panelLight,
      ),
    );
  }

  Future<void> _sendSos() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('SOS — გადაუდებელი შემთხვევა'),
        content: const Text(
          'ეს შექმნის SOS განგაშს MOONRIDE-ის ადმინისტრატორთან და შემდეგ '
          'გაგიხსნის 112-ზე დარეკვას. სიცოცხლის ან ჯანმრთელობის საფრთხისას '
          'დაუყოვნებლივ დაუკავშირდი 112-ს.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('გაუქმება'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: MoonrideColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('SOS გაგზავნა და 112'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    double? latitude;
    double? longitude;
    String? recordError;

    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.denied &&
          permission != LocationPermission.deniedForever) {
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        latitude = position.latitude;
        longitude = position.longitude;
      }
    } catch (_) {
      // The SOS can still be sent without coordinates.
    }

    try {
      await _db.rpc('go_create_sos_alert', params: {
        'p_ride_id': widget.activeRideId,
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_note': null,
      });
    } catch (error) {
      recordError = error.toString();
    }

    try {
      final launched = await launchUrl(Uri(scheme: 'tel', path: '112'));
      if (!launched) {
        _message('112-ზე ზარის ფანჯარა ვერ გაიხსნა. აკრიფე 112 ხელით.',
            error: true);
      } else if (recordError == null) {
        _message('SOS განგაში დაფიქსირდა. უკავშირდები 112-ს.');
      } else {
        _message(
          '112-ზე დარეკვა შეგიძლია. SOS სერვერზე ვერ ჩაიწერა: ${' + 'recordError}',
          error: true,
        );
      }
    } catch (error) {
      _message(
        'აკრიფე 112 ხელით. SOS-ის ჩაწერის სტატუსი: '
        '${' + 'recordError ?? ' + "'შეცდომა: $error'}",
        error: true,
      );
    }
  }

  Future<void> _newTicket() async {
    final subject = TextEditingController();
    final body = TextEditingController();
    String category = 'ride';
    try {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('მხარდაჭერის მოთხოვნა'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: category,
                    decoration: const InputDecoration(labelText: 'თემა'),
                    items: const [
                      DropdownMenuItem(value: 'ride', child: Text('მგზავრობა')),
                      DropdownMenuItem(value: 'payment', child: Text('გადახდა')),
                      DropdownMenuItem(value: 'account', child: Text('ანგარიში')),
                      DropdownMenuItem(value: 'driver', child: Text('მძღოლი')),
                      DropdownMenuItem(value: 'safety', child: Text('უსაფრთხოება')),
                      DropdownMenuItem(value: 'other', child: Text('სხვა')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => category = value);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: subject,
                    maxLength: 160,
                    decoration: const InputDecoration(labelText: 'სათაური'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: body,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 5000,
                    decoration: const InputDecoration(
                      labelText: 'აღწერე პრობლემა',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('გაუქმება'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('გაგზავნა'),
              ),
            ],
          ),
        ),
      );
      if (accepted != true) return;

      if (subject.text.trim().length < 3 || body.text.trim().isEmpty) {
        _message('შეავსე სათაური და აღწერა.', error: true);
        return;
      }

      final result = await _db.rpc('go_create_support_ticket', params: {
        'p_category': category,
        'p_subject': subject.text.trim(),
        'p_message': body.text.trim(),
        'p_ride_id': widget.activeRideId,
      });
      final id = result?.toString();
      if (id == null || id.isEmpty) {
        throw Exception('სერვერმა ბილეთის ნომერი არ დააბრუნა.');
      }
      _message('მოთხოვნა გაიგზავნა მხარდაჭერის გუნდთან.');
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => MoonrideSupportConversationPage(
          userId: widget.userId,
          role: widget.role,
          ticketId: id,
          subject: subject.text.trim(),
        ),
      ));
    } catch (error) {
      _message('მოთხოვნის გაგზავნა ვერ მოხერხდა: $error', error: true);
    } finally {
      subject.dispose();
      body.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('უსაფრთხოება და დახმარება')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.health_and_safety_outlined,
                          color: MoonrideColors.danger, size: 28),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'SOS / 112',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 18),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'SOS ინახება ადმინისტრატორის განგაშების სიაში. '
                    'გადაუდებელი დახმარების სამსახური 112 ცალკე იხსნება.',
                    style: TextStyle(
                        color: MoonrideColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: MoonrideColors.danger,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _sendSos,
                      icon: const Icon(Icons.sos),
                      label: const Text('SOS გაგზავნა და 112-ზე დარეკვა'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'ჩემი მხარდაჭერის მოთხოვნები',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                ),
              ),
              IconButton(
                tooltip: 'ახალი მოთხოვნა',
                onPressed: _newTicket,
                icon: const Icon(Icons.add_circle_outline,
                    color: MoonrideColors.blue),
              ),
            ],
          ),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _tickets,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _SupportNotice(
                  text: 'მოთხოვნების ჩატვირთვა ვერ მოხერხდა: '
                      '${' + 'snapshot.error}',
                );
              }
              if (!snapshot.hasData) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final rows = snapshot.data!;
              if (rows.isEmpty) {
                return const _SupportNotice(
                  text: 'მოთხოვნები ჯერ არ გაქვს. ახალი მოთხოვნის '
                      'შესაქმნელად დააჭირე + ღილაკს.',
                );
              }
              return Column(
                children: rows
                    .map((ticket) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.support_agent,
                                color: MoonrideColors.blue),
                            title: Text(ticket['subject']?.toString() ?? ''),
                            subtitle: Text(
                              '${' + "ticket['category']" + '} • '
                              '${' + "ticket['status']" + '}',
                              style: const TextStyle(
                                  color: MoonrideColors.muted, fontSize: 11),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    MoonrideSupportConversationPage(
                                  userId: widget.userId,
                                  role: widget.role,
                                  ticketId: ticket['id'].toString(),
                                  subject: ticket['subject'].toString(),
                                ),
                              ),
                            ),
                          ),
                        ))
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class MoonrideSupportConversationPage extends StatefulWidget {
  const MoonrideSupportConversationPage({
    super.key,
    required this.userId,
    required this.role,
    required this.ticketId,
    required this.subject,
  });

  final String userId;
  final String role;
  final String ticketId;
  final String subject;

  @override
  State<MoonrideSupportConversationPage> createState() =>
      _MoonrideSupportConversationPageState();
}

class _MoonrideSupportConversationPageState
    extends State<MoonrideSupportConversationPage> {
  final SupabaseClient _db = Supabase.instance.client;
  final TextEditingController _message = TextEditingController();
  late final Stream<List<Map<String, dynamic>>> _messages;
  bool _busy = false;
  bool _resolve = false;

  @override
  void initState() {
    super.initState();
    _messages = _db
        .from('go_support_messages')
        .stream(primaryKey: ['id'])
        .eq('ticket_id', widget.ticketId)
        .order('created_at');
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (_busy || text.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _db.rpc('go_add_support_message', params: {
        'p_ticket_id': widget.ticketId,
        'p_message': text,
        'p_resolve': widget.role == 'master_admin' && _resolve,
      });
      _message.clear();
      if (mounted) {
        setState(() => _resolve = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('პასუხი გაიგზავნა.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('პასუხის გაგზავნა ვერ მოხერხდა: $error'),
            backgroundColor: MoonrideColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.role == 'master_admin';
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.subject, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _messages,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('შეტყობინებები ვერ ჩაიტვირთა: '
                        '${' + 'snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snapshot.data!;
                if (rows.isEmpty) {
                  return const Center(child: Text('შეტყობინებები ჯერ არ არის.'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final mine = row['sender_user_id'] == widget.userId;
                    return Align(
                      alignment:
                          mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 330),
                        margin: const EdgeInsets.symmetric(vertical: 5),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: mine
                              ? MoonrideColors.blue.withValues(alpha: 0.12)
                              : MoonrideColors.panelLight,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mine ? 'შენ' : (row['sender_role'] ?? 'მხარდაჭერა').toString(),
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: MoonrideColors.muted,
                                  fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(row['body']?.toString() ?? ''),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (isAdmin)
            SwitchListTile(
              value: _resolve,
              onChanged: (value) => setState(() => _resolve = value),
              title: const Text('პასუხთან ერთად ბილეთის მოგვარება'),
              dense: true,
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _message,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 5000,
                      decoration: const InputDecoration(
                        hintText: 'შეტყობინება...',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : _send,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MoonrideAdminSafetyInbox extends StatefulWidget {
  const MoonrideAdminSafetyInbox({super.key, required this.userId});

  final String userId;

  @override
  State<MoonrideAdminSafetyInbox> createState() =>
      _MoonrideAdminSafetyInboxState();
}

class _MoonrideAdminSafetyInboxState extends State<MoonrideAdminSafetyInbox> {
  final SupabaseClient _db = Supabase.instance.client;
  late final Stream<List<Map<String, dynamic>>> _alerts;
  late final Stream<List<Map<String, dynamic>>> _tickets;

  @override
  void initState() {
    super.initState();
    _alerts = _db
        .from('go_sos_alerts')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(100);
    _tickets = _db
        .from('go_support_tickets')
        .stream(primaryKey: ['id'])
        .order('last_message_at', ascending: false)
        .limit(100);
  }

  void _message(String value, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor:
            error ? MoonrideColors.danger : MoonrideColors.panelLight,
      ),
    );
  }

  Future<void> _setAlertStatus(
      Map<String, dynamic> alert, String status) async {
    try {
      await _db.rpc('go_admin_set_sos_status', params: {
        'p_alert_id': alert['id'],
        'p_status': status,
        'p_resolution_note': status == 'resolved'
            ? 'დამუშავებულია MASTER ADMIN-ის მიერ.'
            : null,
      });
      _message(status == 'resolved'
          ? 'SOS განგაში დასრულებულად მოინიშნა.'
          : 'SOS განგაში მიღებულად მოინიშნა.');
    } catch (error) {
      _message('SOS სტატუსი ვერ განახლდა: $error', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SOS და მხარდაჭერის ცენტრი')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Text(
            'SOS განგაშები',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _alerts,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _SupportNotice(
                    text: 'SOS სიის ჩატვირთვა ვერ მოხერხდა: ${' + 'snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snapshot.data!;
              if (rows.isEmpty) {
                return const _SupportNotice(
                    text: 'ახალი SOS განგაში ჯერ არ არის.');
              }
              return Column(
                children: rows.map((alert) {
                  final lat = alert['latitude'];
                  final lon = alert['longitude'];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.sos,
                                  color: MoonrideColors.danger),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${' + "alert['reporter_role']" + '} • '
                                  '${' + "alert['status']" + '}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900),
                                ),
                              ),
                            ],
                          ),
                          Text('მგზავრობა: ${' + "alert['ride_id'] ?? '—'}"),
                          Text('GPS: ${' + 'lat ?? ' + "'—'}, ${lon ?? '—'}"),
                          Text('დრო: ${' + "alert['created_at'] ?? '—'}",
                              style: const TextStyle(
                                  color: MoonrideColors.muted, fontSize: 11)),
                          if (alert['status'] != 'resolved')
                            Wrap(
                              spacing: 8,
                              children: [
                                if (alert['status'] == 'open')
                                  OutlinedButton(
                                    onPressed: () =>
                                        _setAlertStatus(alert, 'acknowledged'),
                                    child: const Text('მიღება'),
                                  ),
                                FilledButton(
                                  onPressed: () =>
                                      _setAlertStatus(alert, 'resolved'),
                                  child: const Text('დასრულება'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 18),
          const Text(
            'მხარდაჭერის ბილეთები',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _tickets,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _SupportNotice(
                    text: 'ბილეთების ჩატვირთვა ვერ მოხერხდა: ${snapshot.error}');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snapshot.data!;
              if (rows.isEmpty) {
                return const _SupportNotice(
                    text: 'მხარდაჭერის მოთხოვნა ჯერ არ არის.');
              }
              return Column(
                children: rows.map((ticket) {
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.support_agent,
                          color: MoonrideColors.blue),
                      title: Text(ticket['subject']?.toString() ?? ''),
                      subtitle: Text(
                        '${' + "ticket['opened_by_role']" + '} • '
                        '${' + "ticket['category']" + '} • '
                        '${' + "ticket['status']" + '} • '
                        '${' + "ticket['priority']" + '}',
                        style: const TextStyle(
                            color: MoonrideColors.muted, fontSize: 11),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => MoonrideSupportConversationPage(
                            userId: widget.userId,
                            role: 'master_admin',
                            ticketId: ticket['id'].toString(),
                            subject: ticket['subject']?.toString() ?? '',
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SupportNotice extends StatelessWidget {
  const _SupportNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            text,
            style: const TextStyle(
                fontSize: 12, color: MoonrideColors.muted, height: 1.4),
          ),
        ),
      );
}
