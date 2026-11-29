import 'package:flutter/material.dart';
import 'package:moonride_core/moonride_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminScopeManagementPage extends StatefulWidget {
  const AdminScopeManagementPage({super.key});

  @override
  State<AdminScopeManagementPage> createState() => _AdminScopeManagementPageState();
}

class _AdminScopeManagementPageState extends State<AdminScopeManagementPage> {
  final SupabaseClient _db = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _memberships = [];
  List<Map<String, dynamic>> _candidates = [];
  List<Map<String, dynamic>> _countries = [];
  List<Map<String, dynamic>> _regions = [];
  List<Map<String, dynamic>> _cities = [];

  static const Map<String, String> _readPermissions = {
    'dashboard.read': 'მთავარი პანელი',
    'rides.read': 'შეკვეთების ნახვა',
    'drivers.read': 'მძღოლების ნახვა',
    'passengers.read': 'მგზავრების ნახვა',
    'vehicles.read': 'ავტომობილების ნახვა',
    'dispatch.read': 'მძღოლების Live GPS რუკა',
  };

  List<Map<String, dynamic>> _asMaps(dynamic value) {
    if (value is! List) return [];
    return value.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait<dynamic>([
        _db.rpc('go_master_admin_list_admin_memberships'),
        _db.from('profiles')
            .select('id,full_name,email,phone,role,account_status,created_at')
            .inFilter('role', const ['passenger', 'admin'])
            .eq('account_status', 'active')
            .order('created_at', ascending: false)
            .limit(500),
        _db.from('countries').select('id,name').eq('is_active', true).order('name'),
        _db.from('regions').select('id,name,country_id').eq('is_active', true).order('name'),
        _db.from('cities').select('id,name,region_id').eq('is_active', true).order('name'),
      ]);
      if (!mounted) return;
      setState(() {
        _memberships = _asMaps(results[0]);
        _candidates = _asMaps(results[1]);
        _countries = _asMaps(results[2]);
        _regions = _asMaps(results[3]);
        _cities = _asMaps(results[4]);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _assignAdmin() async {
    if (_candidates.isEmpty || _countries.isEmpty) {
      _message('ჯერ შექმენი ცალკე აქტიური ანგარიში და დარწმუნდი, რომ ქვეყანაა აქტიური.', error: true);
      return;
    }

    String? selectedUserId = _candidates.first['id'].toString();
    String scopeType = 'city';
    String? selectedCountryId = _countries.first['id'].toString();
    final firstRegions = _regions.where((r) => r['country_id'].toString() == selectedCountryId).toList();
    String? selectedRegionId = firstRegions.isEmpty ? null : firstRegions.first['id'].toString();
    final firstCities = _cities.where((c) => c['region_id']?.toString() == selectedRegionId).toList();
    String? selectedCityId = firstCities.isEmpty ? null : firstCities.first['id'].toString();
    final selectedPermissions = <String>{
      'dashboard.read', 'rides.read', 'drivers.read',
      'passengers.read', 'vehicles.read', 'dispatch.read',
    };
    final reason = TextEditingController(text: 'ქალაქის ოპერაციული ადმინისტრატორის მინიჭება');

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final availableRegions = _regions.where((r) => r['country_id'].toString() == selectedCountryId).toList();
          final availableCities = _cities.where((c) => c['region_id']?.toString() == selectedRegionId).toList();
          final canSave = selectedUserId != null &&
              selectedCountryId != null &&
              selectedPermissions.contains('dashboard.read') &&
              (scopeType == 'country' ||
                  (selectedRegionId != null && (scopeType != 'city' || selectedCityId != null)));

          return AlertDialog(
            title: const Text('ადმინისტრატორის მინიჭება'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'აირჩიე უკვე შექმნილი ცალკე ანგარიში. მისი როლი გახდება admin და წვდომა შემოიფარგლება ქვემოთ არჩეული არეალითა და უფლებებით.',
                      style: TextStyle(fontSize: 12, color: MoonrideColors.muted),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedUserId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'ანგარიში'),
                      items: _candidates.map((user) {
                        final label = (user['full_name'] ?? 'სახელის გარეშე').toString() +
                            ' • ' + (user['email'] ?? user['phone'] ?? user['id']).toString() +
                            ' (' + user['role'].toString() + ')';
                        return DropdownMenuItem(value: user['id'].toString(), child: Text(label, overflow: TextOverflow.ellipsis));
                      }).toList(),
                      onChanged: (value) => setDialogState(() => selectedUserId = value),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: scopeType,
                      decoration: const InputDecoration(labelText: 'წვდომის არეალი'),
                      items: const [
                        DropdownMenuItem(value: 'city', child: Text('ქალაქი')),
                        DropdownMenuItem(value: 'region', child: Text('რეგიონი')),
                        DropdownMenuItem(value: 'country', child: Text('ქვეყანა')),
                      ],
                      onChanged: (value) => setDialogState(() {
                        scopeType = value ?? 'city';
                        if (scopeType == 'country') {
                          selectedRegionId = null;
                          selectedCityId = null;
                        } else {
                          selectedRegionId = availableRegions.isEmpty ? null : availableRegions.first['id'].toString();
                          final nextCities = _cities.where((c) => c['region_id']?.toString() == selectedRegionId).toList();
                          selectedCityId = scopeType == 'city' && nextCities.isNotEmpty ? nextCities.first['id'].toString() : null;
                        }
                      }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedCountryId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'ქვეყანა'),
                      items: _countries.map((row) => DropdownMenuItem(
                        value: row['id'].toString(),
                        child: Text(row['name'].toString()),
                      )).toList(),
                      onChanged: (value) => setDialogState(() {
                        selectedCountryId = value;
                        final nextRegions = _regions.where((r) => r['country_id'].toString() == value).toList();
                        selectedRegionId = scopeType == 'country' || nextRegions.isEmpty ? null : nextRegions.first['id'].toString();
                        final nextCities = _cities.where((c) => c['region_id']?.toString() == selectedRegionId).toList();
                        selectedCityId = scopeType == 'city' && nextCities.isNotEmpty ? nextCities.first['id'].toString() : null;
                      }),
                    ),
                    if (scopeType != 'country') ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: availableRegions.any((r) => r['id'].toString() == selectedRegionId) ? selectedRegionId : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'რეგიონი'),
                        items: availableRegions.map((row) => DropdownMenuItem(
                          value: row['id'].toString(),
                          child: Text(row['name'].toString()),
                        )).toList(),
                        onChanged: (value) => setDialogState(() {
                          selectedRegionId = value;
                          final nextCities = _cities.where((c) => c['region_id']?.toString() == value).toList();
                          selectedCityId = scopeType == 'city' && nextCities.isNotEmpty ? nextCities.first['id'].toString() : null;
                        }),
                      ),
                    ],
                    if (scopeType == 'city') ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: availableCities.any((c) => c['id'].toString() == selectedCityId) ? selectedCityId : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'ქალაქი'),
                        items: availableCities.map((row) => DropdownMenuItem(
                          value: row['id'].toString(),
                          child: Text(row['name'].toString()),
                        )).toList(),
                        onChanged: (value) => setDialogState(() => selectedCityId = value),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text('უფლებები', style: TextStyle(fontWeight: FontWeight.w900)),
                    const Text(
                      'ამ ეტაპზე ვანიჭებთ მხოლოდ წაკითხვის უფლებებს. ცვლილებების/დამტკიცების უფლებები დაემატება ცალკე უსაფრთხოების ტესტების შემდეგ.',
                      style: TextStyle(fontSize: 11, color: MoonrideColors.muted),
                    ),
                    ..._readPermissions.entries.map((entry) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: selectedPermissions.contains(entry.key),
                      title: Text(entry.value, style: const TextStyle(fontSize: 12)),
                      onChanged: (checked) => setDialogState(() {
                        if (checked == true) {
                          selectedPermissions.add(entry.key);
                        } else {
                          selectedPermissions.remove(entry.key);
                        }
                      }),
                    )),
                    TextField(controller: reason, decoration: const InputDecoration(labelText: 'მიზეზი / შენიშვნა')),
                    if (!selectedPermissions.contains('dashboard.read'))
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'dashboard.read სავალდებულოა, რათა ადმინისტრატორმა თავისი ქალაქის პანელი გახსნას.',
                          style: TextStyle(color: MoonrideColors.danger, fontSize: 11),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('გაუქმება')),
              FilledButton(
                onPressed: canSave ? () => Navigator.pop(dialogContext, {
                  'p_user_id': selectedUserId,
                  'p_scope_type': scopeType,
                  'p_country_id': selectedCountryId,
                  'p_region_id': scopeType == 'country' ? null : selectedRegionId,
                  'p_city_id': scopeType == 'city' ? selectedCityId : null,
                  'p_permissions': selectedPermissions.toList(),
                  'p_valid_until': null,
                  'p_reason': reason.text.trim(),
                }) : null,
                child: const Text('მინიჭება'),
              ),
            ],
          );
        },
      ),
    );

    reason.dispose();
    if (payload == null) return;
    try {
      await _db.rpc('go_master_admin_assign_admin_scope', params: payload);
      _message('ადმინისტრატორის როლი და არეალი მიენიჭა.');
      await _load();
    } catch (error) {
      _message('მინიჭება ვერ შესრულდა: $error', error: true);
    }
  }

  Future<void> _revoke(Map<String, dynamic> membership) async {
    final reason = TextEditingController(text: 'ადმინისტრატორის წვდომის გაუქმება');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('წვდომის გაუქმება'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text((membership['full_name'] ?? membership['user_id']).toString()),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'მიზეზი')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('უკან')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('გაუქმება')),
        ],
      ),
    );
    final reasonText = reason.text.trim();
    reason.dispose();
    if (confirmed != true) return;
    try {
      await _db.rpc('go_master_admin_revoke_admin_scope', params: {
        'p_membership_id': membership['membership_id'],
        'p_reason': reasonText,
      });
      _message('ადმინისტრატორის წვდომა გაუქმდა.');
      await _load();
    } catch (error) {
      _message('წვდომის გაუქმება ვერ მოხერხდა: $error', error: true);
    }
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? MoonrideColors.danger : MoonrideColors.blue,
    ));
  }

  String _scopeLabel(Map<String, dynamic> row) {
    switch (row['scope_type']) {
      case 'country':
        return 'ქვეყანა: ' + (row['country_name'] ?? '—').toString();
      case 'region':
        return 'რეგიონი: ' + (row['region_name'] ?? '—').toString() + ' • ' + (row['country_name'] ?? '—').toString();
      default:
        return 'ქალაქი: ' + (row['city_name'] ?? '—').toString() + ' • ' + (row['region_name'] ?? '—').toString();
    }
  }

  bool _isActive(Map<String, dynamic> row) {
    if (row['is_active'] != true || row['revoked_at'] != null) return false;
    final until = DateTime.tryParse((row['valid_until'] ?? '').toString());
    return until == null || until.isAfter(DateTime.now().toUtc());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ადმინისტრატორების მართვა'),
        actions: [
          IconButton(tooltip: 'განახლება', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _assignAdmin,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('ადმინისტრატორის დამატება'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _load, child: const Text('ხელახლა ცდა')),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('უსაფრთხოების წესი', style: TextStyle(fontWeight: FontWeight.w900)),
                              const SizedBox(height: 5),
                              const Text(
                                'ადმინისტრატორი იღებს მხოლოდ მისთვის მინიჭებული ქვეყნის, რეგიონის ან ქალაქის წვდომას. Master Admin ინარჩუნებს გლობალურ უფლებებს. ამ ეკრანიდან მინიჭებული უფლებები ამ ეტაპზე მხოლოდ წაკითხვითია.',
                                style: TextStyle(fontSize: 12, color: MoonrideColors.muted),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'აქტიური მინიჭებები: ' + _memberships.where(_isActive).length.toString(),
                                style: const TextStyle(color: MoonrideColors.blue, fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_memberships.isEmpty)
                        const Card(child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text('ადმინისტრატორის მინიჭება ჯერ არ არსებობს.'),
                        )),
                      ..._memberships.map((row) {
                        final active = _isActive(row);
                        final permissions = (row['permissions'] as List?)?.map((v) => v.toString()).toList() ?? const <String>[];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(13),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.admin_panel_settings_outlined, color: MoonrideColors.blue),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        (row['full_name'] ?? 'Admin').toString(),
                                        style: const TextStyle(fontWeight: FontWeight.w900),
                                      ),
                                    ),
                                    _MembershipStatus(active: active),
                                  ],
                                ),
                                Text((row['email'] ?? row['phone'] ?? row['user_id']).toString(),
                                    style: const TextStyle(fontSize: 11, color: MoonrideColors.muted)),
                                const SizedBox(height: 5),
                                Text(_scopeLabel(row), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                if (row['valid_until'] != null)
                                  Text('ვადა: ' + row['valid_until'].toString(), style: const TextStyle(fontSize: 10, color: MoonrideColors.muted)),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 5,
                                  runSpacing: 5,
                                  children: permissions.map((permission) => Chip(
                                    label: Text(_readPermissions[permission] ?? permission, style: const TextStyle(fontSize: 9)),
                                    visualDensity: VisualDensity.compact,
                                  )).toList(),
                                ),
                                if (active)
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      onPressed: () => _revoke(row),
                                      icon: const Icon(Icons.block),
                                      label: const Text('წვდომის გაუქმება'),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
    );
  }
}

class _MembershipStatus extends StatelessWidget {
  const _MembershipStatus({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? MoonrideColors.success : MoonrideColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(
        active ? 'აქტიური' : 'არააქტიური',
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }
}
