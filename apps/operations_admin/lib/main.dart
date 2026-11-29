import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:moonride_core/moonride_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  await initializeMoonride();
  runApp(const MoonrideOperationsAdminApp());
}

class MoonrideOperationsAdminApp extends StatelessWidget {
  const MoonrideOperationsAdminApp({super.key});

  @override
  Widget build(BuildContext context) => MoonrideApp(
        appName: 'MOONRIDE ADMIN',
        expectedRole: 'admin',
        homeBuilder: (context, user, profile) =>
            OperationsAdminHome(user: user, profile: profile),
      );
}

class OperationsAdminHome extends StatefulWidget {
  const OperationsAdminHome({
    super.key,
    required this.user,
    required this.profile,
  });

  final User user;
  final Map<String, dynamic> profile;

  @override
  State<OperationsAdminHome> createState() => _OperationsAdminHomeState();
}

class _OperationsAdminHomeState extends State<OperationsAdminHome> {
  final SupabaseClient _db = Supabase.instance.client;
  Timer? _refreshTimer;

  bool _loading = true;
  String? _error;
  int _tab = 0;
  String? _selectedCityId;

  List<Map<String, dynamic>> _cities = [];
  List<Map<String, dynamic>> _memberships = [];
  Map<String, dynamic> _dashboard = {};
  List<Map<String, dynamic>> _rides = [];
  List<Map<String, dynamic>> _drivers = [];
  List<Map<String, dynamic>> _passengers = [];
  List<Map<String, dynamic>> _vehicles = [];
  List<Map<String, dynamic>> _liveDrivers = [];
  Set<String> _permissions = {};
  final Map<String, String> _sectionErrors = {};

  List<Map<String, dynamic>> _asMaps(dynamic value) {
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is! Map) return {};
    return Map<String, dynamic>.from(value);
  }

  Map<String, dynamic>? get _selectedCity {
    for (final city in _cities) {
      if (city['id'].toString() == _selectedCityId) return city;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshLiveData(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<dynamic> _safeRpc(
    String function,
    Map<String, dynamic> params,
  ) async {
    try {
      return await _db.rpc(function, params: params);
    } catch (error) {
      _sectionErrors[function] = error.toString();
      return null;
    }
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _sectionErrors.clear();
      });
    }

    try {
      final cityRows = await _db.rpc('go_admin_my_scoped_cities');
      final membershipRows = await _db.rpc('go_admin_my_memberships');
      final cities = _asMaps(cityRows);
      final memberships = _asMaps(membershipRows);

      if (!mounted) return;
      setState(() {
        _cities = cities;
        _memberships = memberships;
        if (_selectedCityId == null ||
            !cities.any((city) => city['id'].toString() == _selectedCityId)) {
          _selectedCityId = cities.isEmpty ? null : cities.first['id'].toString();
        }
      });

      if (cities.isEmpty) {
        setState(() {
          _loading = false;
          _error =
              'შენს ანგარიშს ჯერ არ აქვს აქტიური ქალაქის წვდომა. Master Admin-მა უნდა მოგანიჭოს ქალაქი და dashboard.read უფლება.';
        });
        return;
      }

      await _loadCity(_selectedCityId!);
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'ადმინისტრატორის მონაცემების ჩატვირთვა ვერ მოხერხდა: $error';
        });
      }
    }
  }

  Set<String> _permissionsForCity(Map<String, dynamic> city) {
    final permissions = <String>{};
    for (final membership in _memberships) {
      final scopeType = membership['scope_type']?.toString();
      final matches = switch (scopeType) {
        'city' => membership['city_id']?.toString() == city['id']?.toString(),
        'region' =>
          membership['region_id']?.toString() == city['region_id']?.toString(),
        'country' =>
          membership['country_id']?.toString() == city['country_id']?.toString(),
        _ => false,
      };
      if (!matches) continue;
      final raw = membership['permissions'];
      if (raw is List) {
        permissions.addAll(raw.map((value) => value.toString()));
      }
    }
    return permissions;
  }

  Future<void> _loadCity(String cityId) async {
    final city = _cities.firstWhere(
      (row) => row['id'].toString() == cityId,
      orElse: () => <String, dynamic>{},
    );
    if (city.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
      _sectionErrors.clear();
      _selectedCityId = cityId;
      _permissions = _permissionsForCity(city);
    });

    final params = <String, dynamic>{'p_city_id': cityId};
    final dashboardRaw =
        await _safeRpc('go_admin_get_scoped_dashboard', params);
    if (dashboardRaw == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = _sectionErrors['go_admin_get_scoped_dashboard'] ??
              'ქალაქის მართვის წვდომა ვერ დადასტურდა.';
        });
      }
      return;
    }

    final dashboard = _asMap(dashboardRaw);
    final rides = _permissions.contains('rides.read')
        ? _asMaps(await _safeRpc(
            'go_admin_get_scoped_rides',
            {...params, 'p_limit': 100},
          ))
        : <Map<String, dynamic>>[];
    final drivers = _permissions.contains('drivers.read')
        ? _asMaps(await _safeRpc(
            'go_admin_get_scoped_drivers',
            {...params, 'p_limit': 150},
          ))
        : <Map<String, dynamic>>[];
    final passengers = _permissions.contains('passengers.read')
        ? _asMaps(await _safeRpc(
            'go_admin_get_scoped_passengers',
            {...params, 'p_limit': 150},
          ))
        : <Map<String, dynamic>>[];
    final vehicles = _permissions.contains('vehicles.read')
        ? _asMaps(await _safeRpc(
            'go_admin_get_scoped_vehicles',
            {...params, 'p_limit': 150},
          ))
        : <Map<String, dynamic>>[];
    final liveDrivers = _permissions.contains('dispatch.read')
        ? _asMaps(await _safeRpc('go_admin_get_scoped_live_drivers', params))
        : <Map<String, dynamic>>[];

    if (!mounted) return;
    setState(() {
      _dashboard = dashboard;
      _rides = rides;
      _drivers = drivers;
      _passengers = passengers;
      _vehicles = vehicles;
      _liveDrivers = liveDrivers;
      _loading = false;
    });
  }

  Future<void> _refreshLiveData() async {
    final city = _selectedCity;
    if (!mounted || city == null || _loading) return;
    final cityId = city['id'].toString();
    final params = <String, dynamic>{'p_city_id': cityId};

    final dashboardRaw =
        await _safeRpc('go_admin_get_scoped_dashboard', params);
    dynamic liveRaw;
    if (_permissions.contains('dispatch.read')) {
      liveRaw = await _safeRpc('go_admin_get_scoped_live_drivers', params);
    }

    if (!mounted) return;
    setState(() {
      if (dashboardRaw != null) _dashboard = _asMap(dashboardRaw);
      if (liveRaw != null) _liveDrivers = _asMaps(liveRaw);
    });
  }

  Future<void> _signOut() async {
    await _db.auth.signOut();
  }

  void _changeCity(String cityId) {
    if (cityId == _selectedCityId) return;
    _loadCity(cityId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MOONRIDE ADMIN',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            Text(
              'ოპერაციული მართვა',
              style: TextStyle(fontSize: 11, color: MoonrideColors.muted),
            ),
          ],
        ),
        actions: [
          if (_cities.length > 1)
            PopupMenuButton<String>(
              tooltip: 'ქალაქის არჩევა',
              icon: const Icon(Icons.location_city),
              onSelected: _changeCity,
              itemBuilder: (context) => _cities
                  .map(
                    (city) => PopupMenuItem<String>(
                      value: city['id'].toString(),
                      child: Text(city['name'].toString()),
                    ),
                  )
                  .toList(),
            ),
          IconButton(
            tooltip: 'განახლება',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'გასვლა',
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _accessState(_error!)
              : Column(
                  children: [
                    _cityBanner(),
                    Expanded(child: _buildTab()),
                  ],
                ),
      bottomNavigationBar: _error == null && !_loading
          ? NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (index) => setState(() => _tab = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'მთავარი',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'შეკვეთები',
                ),
                NavigationDestination(
                  icon: Icon(Icons.local_taxi_outlined),
                  selectedIcon: Icon(Icons.local_taxi),
                  label: 'მძღოლები',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: 'მგზავრები',
                ),
                NavigationDestination(
                  icon: Icon(Icons.directions_car_outlined),
                  selectedIcon: Icon(Icons.directions_car),
                  label: 'მანქანები',
                ),
                NavigationDestination(
                  icon: Icon(Icons.map_outlined),
                  selectedIcon: Icon(Icons.map),
                  label: 'რუკა',
                ),
              ],
            )
          : null,
    );
  }

  Widget _cityBanner() {
    final city = _selectedCity;
    if (city == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MoonrideColors.blue.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_on_outlined, color: MoonrideColors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${city['name']} • ${city['region_name']}, ${city['country_name']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const Icon(Icons.verified_user_outlined,
              size: 17, color: MoonrideColors.success),
        ],
      ),
    );
  }

  Widget _buildTab() {
    return switch (_tab) {
      0 => _overview(),
      1 => _ridesTab(),
      2 => _driversTab(),
      3 => _passengersTab(),
      4 => _vehiclesTab(),
      5 => _mapTab(),
      _ => _overview(),
    };
  }

  Widget _overview() {
    final counts = _asMap(_dashboard['counts']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: MoonrideColors.blue.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: MoonrideColors.blue.withValues(alpha: 0.18),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.visibility_outlined, color: MoonrideColors.blue),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'უსაფრთხო რეჟიმი: ამ ვერსიაში ოპერაციული პანელი მხოლოდ ნახვის უფლებებს იყენებს.',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.7,
          children: [
            _MetricCard(title: 'მგზავრები', value: _count(counts['passengers']), icon: Icons.people_alt_outlined),
            _MetricCard(title: 'მძღოლები', value: _count(counts['drivers']), icon: Icons.local_taxi_outlined),
            _MetricCard(title: 'ონლაინ მძღოლები', value: _count(counts['online_drivers']), icon: Icons.wifi_tethering, accent: MoonrideColors.success),
            _MetricCard(title: 'ავტომობილები', value: _count(counts['vehicles']), icon: Icons.directions_car_outlined),
            _MetricCard(title: 'აქტიური შეკვეთები', value: _count(counts['active_rides']), icon: Icons.route_outlined),
            _MetricCard(title: 'მძღოლს ელოდება', value: _count(counts['waiting_requests']), icon: Icons.hourglass_top, accent: MoonrideColors.warning),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.schedule, color: MoonrideColors.blue),
            title: const Text('მონაცემები ახლდება ავტომატურად'),
            subtitle: const Text('მძღოლების ონლაინ სტატუსი და ქალაქის მაჩვენებლები ახლდება 30 წამში ერთხელ.'),
            trailing: Text(
              _date(_dashboard['generated_at']),
              style: const TextStyle(fontSize: 10, color: MoonrideColors.muted),
            ),
          ),
        ),
        if (_sectionErrors.isNotEmpty) _sectionErrorCard(),
      ],
    );
  }

  Widget _ridesTab() {
    if (!_permissions.contains('rides.read')) return _permissionNotice('rides.read');
    if (_rides.isEmpty) return _empty('შეკვეთები ჯერ არ არის.');
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _rides.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final ride = _rides[index];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'შეკვეთა • ${ride['category_code'] ?? '—'}',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                    _StatusChip(ride['status']?.toString() ?? '—'),
                  ],
                ),
                const SizedBox(height: 8),
                _AddressLine(icon: Icons.trip_origin, color: MoonrideColors.success, text: ride['pickup_address']?.toString() ?? 'საწყისი მისამართი უცნობია'),
                _AddressLine(icon: Icons.location_on, color: MoonrideColors.blue, text: ride['dropoff_address']?.toString() ?? 'დანიშნულება უცნობია'),
                const Divider(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${ride['passenger_name'] ?? 'მგზავრი'} • ${_date(ride['requested_at'])}',
                        style: const TextStyle(fontSize: 11, color: MoonrideColors.muted),
                      ),
                    ),
                    Text(
                      '${ride['fare_amount'] ?? '—'} ${ride['currency_code'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w900, color: MoonrideColors.blue),
                    ),
                  ],
                ),
                Text(
                  'მძღოლი: ${ride['driver_name'] ?? 'ჯერ არ არის მინიჭებული'} • გადახდა: ${ride['payment_method'] ?? '—'} (${ride['payment_status'] ?? '—'})',
                  style: const TextStyle(fontSize: 10, color: MoonrideColors.muted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _driversTab() {
    if (!_permissions.contains('drivers.read')) return _permissionNotice('drivers.read');
    if (_drivers.isEmpty) return _empty('ამ ქალაქში მძღოლები ჯერ არ არის.');
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _drivers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final driver = _drivers[index];
        final online = driver['is_online'] == true;
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: online ? MoonrideColors.success.withValues(alpha: 0.14) : MoonrideColors.panelLight,
              child: Icon(Icons.person, color: online ? MoonrideColors.success : MoonrideColors.muted),
            ),
            title: Text(
              driver['full_name']?.toString().trim().isNotEmpty == true ? driver['full_name'].toString() : 'მძღოლი',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              '${driver['phone'] ?? 'ტელეფონი —'}\n${driver['vehicle_make'] ?? ''} ${driver['vehicle_model'] ?? ''} • ${driver['vehicle_plate'] ?? 'მანქანა არ არის'}\nდადასტურება: ${driver['approval_status'] ?? '—'}',
              style: const TextStyle(fontSize: 11, color: MoonrideColors.muted),
            ),
            isThreeLine: true,
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.circle, size: 12, color: online ? MoonrideColors.success : MoonrideColors.muted),
                const SizedBox(height: 4),
                Text(online ? 'ONLINE' : 'OFFLINE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: online ? MoonrideColors.success : MoonrideColors.muted)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _passengersTab() {
    if (!_permissions.contains('passengers.read')) return _permissionNotice('passengers.read');
    if (_passengers.isEmpty) return _empty('ამ ქალაქში მგზავრობის ისტორია ჯერ არ არის.');
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _passengers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final passenger = _passengers[index];
        return Card(
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: MoonrideColors.panelLight,
              child: Icon(Icons.person_outline, color: MoonrideColors.blue),
            ),
            title: Text(
              passenger['full_name']?.toString().trim().isNotEmpty == true ? passenger['full_name'].toString() : 'მგზავრი',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              '${passenger['phone'] ?? 'ტელეფონი —'} • ${passenger['email'] ?? 'ელფოსტა —'}\nმგზავრობები: ${passenger['ride_count'] ?? 0} • ბოლო: ${_date(passenger['last_ride_at'])}',
              style: const TextStyle(fontSize: 11, color: MoonrideColors.muted),
            ),
            isThreeLine: true,
            trailing: _StatusChip(passenger['account_status']?.toString() ?? '—'),
          ),
        );
      },
    );
  }

  Widget _vehiclesTab() {
    if (!_permissions.contains('vehicles.read')) return _permissionNotice('vehicles.read');
    if (_vehicles.isEmpty) return _empty('ამ ქალაქში ავტომობილები ჯერ არ არის.');
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _vehicles.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final vehicle = _vehicles[index];
        return Card(
          child: ListTile(
            leading: const Icon(Icons.directions_car, color: MoonrideColors.blue),
            title: Text(
              '${vehicle['make'] ?? ''} ${vehicle['model'] ?? ''} • ${vehicle['plate_number'] ?? '—'}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              'მძღოლი: ${vehicle['driver_name'] ?? '—'} • კატეგორია: ${vehicle['category_code'] ?? '—'} • ${vehicle['year'] ?? ''}',
              style: const TextStyle(fontSize: 11, color: MoonrideColors.muted),
            ),
            trailing: _StatusChip(vehicle['approval_status']?.toString() ?? '—'),
          ),
        );
      },
    );
  }

  Widget _mapTab() {
    if (!_permissions.contains('dispatch.read')) return _permissionNotice('dispatch.read');
    final city = _selectedCity;
    if (city == null) return _empty('ქალაქი არ არის არჩეული.');

    double? latitude = (city['latitude'] as num?)?.toDouble();
    double? longitude = (city['longitude'] as num?)?.toDouble();
    if ((latitude == null || longitude == null) && _liveDrivers.isNotEmpty) {
      latitude = (_liveDrivers.first['latitude'] as num?)?.toDouble();
      longitude = (_liveDrivers.first['longitude'] as num?)?.toDouble();
    }
    if (latitude == null || longitude == null) {
      return _empty('ქალაქის ცენტრის კოორდინატები არ არის მითითებული.');
    }

    final points = _liveDrivers.where((driver) =>
        driver['latitude'] is num && driver['longitude'] is num).toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: 430,
            child: FlutterMap(
              options: MapOptions(initialCenter: LatLng(latitude, longitude), initialZoom: 12),
              children: [
                TileLayer(
                  urlTemplate: moonrideTomTomApiKey.isNotEmpty
                      ? 'https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png?key=$moonrideTomTomApiKey'
                      : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  maxNativeZoom: 19,
                  userAgentPackageName: 'ge.moonride.operationsadmin',
                ),
                RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution(moonrideTomTomApiKey.isNotEmpty ? '© TomTom' : '© OpenStreetMap contributors'),
                  ],
                ),
                MarkerLayer(
                  markers: points.map((driver) => Marker(
                    point: LatLng(
                      (driver['latitude'] as num).toDouble(),
                      (driver['longitude'] as num).toDouble(),
                    ),
                    width: 44,
                    height: 48,
                    child: Container(
                      decoration: const BoxDecoration(color: MoonrideColors.blue, shape: BoxShape.circle),
                      child: const Icon(Icons.local_taxi, color: Colors.white, size: 25),
                    ),
                  )).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'აქტიური GPS წერტილები: ${points.length}. მოძველებული ლოკაცია რუკაზე არ ჩანს.',
          style: const TextStyle(fontSize: 11, color: MoonrideColors.muted),
        ),
      ],
    );
  }

  Widget _permissionNotice(String permission) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 44, color: MoonrideColors.muted),
            const SizedBox(height: 12),
            const Text('ამ განყოფილებაზე წვდომა არ გაქვს.', style: TextStyle(fontWeight: FontWeight.w800), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              'საჭირო უფლება: $permission. მიმართე Master Admin-ს.',
              style: const TextStyle(color: MoonrideColors.muted, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _accessState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.admin_panel_settings_outlined, size: 54, color: MoonrideColors.blue),
            const SizedBox(height: 16),
            const Text(
              'ადმინისტრატორის წვდომა არ არის გამართული',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: MoonrideColors.muted)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('ხელახლა შემოწმება'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionErrorCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('ზოგიერთი განყოფილება ვერ ჩაიტვირთა', style: TextStyle(fontWeight: FontWeight.w800)),
            ..._sectionErrors.entries.map(
              (entry) => Text(
                '${entry.key}: ${entry.value}',
                style: const TextStyle(fontSize: 10, color: MoonrideColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inbox_outlined, size: 44, color: MoonrideColors.muted),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: MoonrideColors.muted)),
          ],
        ),
      ),
    );
  }

  String _count(dynamic value) => value == null ? '0' : value.toString();

  String _date(dynamic value) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value.toString());
    if (date == null) return '—';
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')}.${local.year} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    this.accent = MoonrideColors.blue,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: accent, size: 24),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: MoonrideColors.ice),
            ),
            Text(title, style: const TextStyle(fontSize: 11, color: MoonrideColors.muted)),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.status);

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toLowerCase();
    final color = switch (normalized) {
      'approved' || 'active' || 'completed' || 'paid' => MoonrideColors.success,
      'pending' || 'requested' || 'searching_driver' => MoonrideColors.warning,
      'rejected' || 'suspended' || 'cancelled' || 'expired' => MoonrideColors.danger,
      _ => MoonrideColors.blue,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _AddressLine extends StatelessWidget {
  const _AddressLine({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }
}
