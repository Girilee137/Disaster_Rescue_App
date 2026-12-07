import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'graph.dart';
import 'sensor_service.dart';
import 'three_html.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const EvacuationApp());
}

class EvacuationApp extends StatelessWidget {
  const EvacuationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Civilian Evacuation',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF10B981),
          surface: Color(0xFF1E293B),
        ),
      ),
      home: const RoleSelectionScreen(),
    );
  }
}

/// Role Selection Screen with Production Dark Slate Theme
class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text(
          'Smart Rescue & Evacuation',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18, color: Color(0xFFF8FAFC)),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              const Text(
                'Civilian & Rescue System',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFFF8FAFC)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Select your portal entry mode below:',
                style: TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              Expanded(
                child: ListView(
                  children: [
                    _buildRoleCard(
                      context,
                      role: 'worker',
                      title: 'Civilian Evacuation Portal',
                      subtitle: 'Select building location, receive real-time fire alerts, and follow green exit routes.',
                      icon: Icons.directions_run,
                      accentColor: const Color(0xFF10B981),
                    ),
                    const SizedBox(height: 16),
                    _buildRoleCard(
                      context,
                      role: 'rescuer',
                      title: 'Rescuer Command Portal',
                      subtitle: 'Select target building, locate trapped survivors via HLK-LD2410C radar, and view tactical routes.',
                      icon: Icons.health_and_safety,
                      accentColor: const Color(0xFF38BDF8),
                    ),
                    const SizedBox(height: 16),
                    _buildRoleCard(
                      context,
                      role: 'admin',
                      title: 'System Admin Portal',
                      subtitle: 'Upload 3D building JSON models, bind dedicated Raspberry Pi nodes, and send alerts.',
                      icon: Icons.admin_panel_settings,
                      accentColor: const Color(0xFF818CF8),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleCard(
    BuildContext context, {
    required String role,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155), width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => RescueHome(role: role)),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accentColor.withAlpha(35),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 28, color: accentColor),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF8FAFC)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8), height: 1.3),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF94A3B8)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RescueHome extends StatefulWidget {
  final String role;
  const RescueHome({super.key, required this.role});

  @override
  State<RescueHome> createState() => _RescueHomeState();
}

class _RescueHomeState extends State<RescueHome> {
  final _sensors = SensorService();
  late final WebViewController _web;
  bool _webReady = false;
  bool _isCutaway = false;

  Map<String, dynamic>? _building;
  Floor? _floor;
  final Map<String, Hazard> _zones = {};
  RouteResult _route = RouteResult([], double.infinity);
  final List<String> _log = [];

  late String _role;
  late DataMode _mode;
  String _myNode = 'N_202';
  bool _hadFire = false;

  String _currentBuildingId = 'BLDG_TECH_PARK';
  final Map<String, Map<String, dynamic>> _loadedBuildings = {};
  final Map<String, String> _buildingPiHosts = {
    'BLDG_TECH_PARK': '192.168.1.100',
    'BLDG_HOSPITAL_01': '192.168.1.105',
    'BLDG_MALL_CENTRAL': '192.168.1.110',
  };

  final _hostCtrl = TextEditingController(text: '192.168.1.100');
  final _fireNumCtrl = TextEditingController(text: '101');
  final _cloudCtrl = TextEditingController(text: 'http://10.0.2.2:4000');

  @override
  void initState() {
    super.initState();
    _role = widget.role;
    _mode = _defaultMode;

    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0F172A))
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {
        _webReady = true;
        _pushBuilding();
        _pushState();
      }))
      ..loadHtmlString(threeHtml, baseUrl: 'https://threejs.org');

    _sensors.stream.listen(_onTelemetry);
    _sensors.status.addListener(() => setState(() {}));

    rootBundle.loadString('assets/building.json').then((s) {
      final b = jsonDecode(s) as Map<String, dynamic>;
      b['name'] = 'Tech Park HQ';
      _loadedBuildings[b['building_id'] as String] = b;
      _loadedBuildings['BLDG_HOSPITAL_01'] = _getHospitalPreset();
      _loadedBuildings['BLDG_MALL_CENTRAL'] = _getMallPreset();
      _setBuilding(b);
    });
  }

  void _setBuilding(Map<String, dynamic> b) {
    final buildingId = (b['building_id'] as String?) ?? 'BLDG_DEFAULT';
    final f = Floor.fromJson((b['floors'] as List)[0] as Map<String, dynamic>);
    setState(() {
      _currentBuildingId = buildingId;
      _loadedBuildings[buildingId] = b;
      _building = b;
      _floor = f;
      if (_buildingPiHosts.containsKey(buildingId)) {
        _hostCtrl.text = _buildingPiHosts[buildingId]!;
      } else {
        _buildingPiHosts[buildingId] = _hostCtrl.text.trim();
      }
      if (!f.nodes.any((n) => n.id == _myNode && !n.isExit)) {
        _myNode = f.nodes.firstWhere((n) => !n.isExit, orElse: () => f.nodes.first).id;
      }
      _zones.clear();
      _recompute();
    });
    _pushBuilding();
    _pushState();
    _addLog('Loaded 3D building: $buildingId');
    _sensors.start(_mode, host: _hostCtrl.text.trim(), cloudUrl: _cloudCtrl.text.trim(), buildingId: buildingId);
  }

  void _onTelemetry(Map<String, dynamic> d) {
    try {
      final bId = d['building_id'] as String?;
      if (bId != null && bId != _currentBuildingId && _mode == DataMode.live) {
        return;
      }

      final s = d['sensors'] as Map<String, dynamic>;
      final smoke = (s['smoke_ppm'] as num).toDouble();
      final flame = s['flame_detected'] == true;
      final level = (d['hazard_level'] as String?) ?? (flame ? 'CRITICAL' : (smoke > 100 ? 'WARNING' : 'NORMAL'));

      final human = s['human_presence'] == true || (s['ld2410c'] != null && s['ld2410c']['presence_detected'] == true);
      final count = (s['people_count'] as num?)?.toInt() ??
          (s['ld2410c'] != null ? (s['ld2410c']['people_count'] as num?)?.toInt() ?? (human ? 1 : 0) : (human ? 1 : 0));
      final dist = (s['target_distance_cm'] as num?)?.toDouble() ??
          (s['ld2410c'] != null ? (s['ld2410c']['target_distance_cm'] as num?)?.toDouble() ?? 0.0 : 0.0);

      setState(() {
        _zones[d['zone'] as String] = Hazard(
          smoke,
          flame,
          level,
          humanPresence: human,
          peopleCount: count,
          targetDistanceCm: dist,
        );
        _recompute();
        _checkFire();
      });
      _pushState();
    } catch (_) {}
  }

  List<String> get _fireZones => _zones.entries.where((e) => e.value.flame).map((e) => e.key).toList();
  int get _totalPeople => _zones.values.where((z) => z.humanPresence).fold(0, (sum, z) => sum + (z.peopleCount > 0 ? z.peopleCount : 1));

  void _checkFire() {
    final fire = _fireZones.isNotEmpty;
    if (fire && !_hadFire) {
      _addLog('ALERT sent to all workers + fire dept (${_fireNumCtrl.text}) - fire in ${_fireZones.join(', ')}');
      HapticFeedback.vibrate();
      SystemSound.play(SystemSoundType.alert);
    } else if (!fire && _hadFire) {
      _addLog('All clear');
    }
    _hadFire = fire;
  }

  void _addLog(String m) {
    final t = TimeOfDay.now().format(context);
    _log.insert(0, '$t  $m');
    if (_log.length > 15) _log.removeLast();
  }

  void _recompute() {
    final f = _floor;
    if (f == null) return;
    final exits = f.nodes.where((n) => n.isExit).map((n) => n.id).toList();
    if (_role == 'rescuer') {
      final inc = f.nodes.where((n) => _zones[n.zone]?.flame == true).toList()
        ..sort((a, b) => _zones[b.zone]!.smoke.compareTo(_zones[a.zone]!.smoke));
      _route = (inc.isEmpty || exits.isEmpty)
          ? RouteResult([], double.infinity)
          : findPath(f, _zones, exits.first, [inc.first.id]);
    } else {
      _route = findPath(f, _zones, _myNode, exits);
    }
  }

  List<DataMode> get _allowedModes => _role == 'rescuer'
      ? [DataMode.mock, DataMode.cloud]
      : (_role == 'worker' ? [DataMode.mock, DataMode.live] : DataMode.values);
  DataMode get _defaultMode => _role == 'rescuer' ? DataMode.cloud : DataMode.live;

  bool get _danger => _route.cost >= 500 && _route.cost != double.infinity;

  void _pushBuilding() {
    if (_webReady && _building != null) _web.runJavaScript('window.setBuilding(${jsonEncode(_building)});');
  }

  void _pushState() {
    final f = _floor;
    if (!_webReady || f == null) return;
    final zones = {
      for (final e in _zones.entries)
        e.key: {
          'smoke': e.value.smoke,
          'flame': e.value.flame,
          'human': e.value.humanPresence,
          'count': e.value.peopleCount,
          'dist': e.value.targetDistanceCm,
        }
    };
    final byId = {for (final n in f.nodes) n.id: n};
    final pts = _route.path.map((id) => [byId[id]!.x, byId[id]!.y, byId[id]!.z]).toList();
    _web.runJavaScript('window.update(${jsonEncode(zones)},${jsonEncode(pts)},$_danger);');
  }

  void _toggleCutaway() {
    setState(() => _isCutaway = !_isCutaway);
    _web.runJavaScript("window.toggleCutaway && window.toggleCutaway();");
  }

  void _resetView() {
    _web.runJavaScript("window.resetView && window.resetView();");
  }

  /// Admin Only 3D Building Upload Dialog
  Future<void> _uploadBuilding() async {
    if (_role != 'admin') return;

    final ctrl = TextEditingController();
    if (mounted) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Upload 3D Building JSON Model', style: TextStyle(color: Color(0xFFF8FAFC), fontSize: 16, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Paste custom building JSON structure. Ensure a unique building_id is specified:', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLines: 8,
                style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 12),
                decoration: const InputDecoration(
                  hintText: '{\n  "building_id": "BLDG_CUSTOM_01",\n  "name": "Custom Tower B",\n  "floors": [...]\n}',
                  hintStyle: TextStyle(color: Color(0xFF64748B)),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              onPressed: () => Navigator.pop(c, true),
              icon: const Icon(Icons.upload, size: 16, color: Colors.black),
              label: const Text('Upload Model', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      if (ok != true) return;
      try {
        final b = jsonDecode(ctrl.text) as Map<String, dynamic>;
        final bId = b['building_id'] as String? ?? 'BLDG_CUSTOM_${DateTime.now().millisecondsSinceEpoch}';
        b['building_id'] = bId;
        b['name'] = b['name'] ?? bId;
        _loadedBuildings[bId] = b;
        _setBuilding(b);
        setState(() => _addLog('Custom 3D building $bId loaded by Admin'));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Invalid building JSON: $e')));
      }
    }
  }

  Map<String, dynamic> _getHospitalPreset() {
    return {
      "building_id": "BLDG_HOSPITAL_01",
      "name": "Hospital Emergency Wing",
      "floors": [{
        "floor_number": 1,
        "size": [40, 26],
        "mesh_data": { "rooms": [
          {"id":"ICU_101","name":"ICU Ward 1","type":"lab","x":-12,"z":6.5,"w":12,"d":9,"doors":[{"wall":"n","at":4,"w":1.6}]},
          {"id":"Triage","name":"Triage Lobby","type":"lobby","x":0,"z":6.5,"w":12,"d":9,"doors":[{"wall":"n","at":0,"w":2}]},
          {"id":"Surgery_102","name":"Surgery OR 2","type":"office","x":12,"z":6.5,"w":12,"d":9,"doors":[{"wall":"n","at":-4,"w":1.6}]},
          {"id":"Pharmacy","name":"Pharmacy Depot","type":"office","x":-12,"z":-6.5,"w":12,"d":9,"doors":[{"wall":"s","at":4,"w":1.6}]},
          {"id":"Exit_North","name":"Emergency Exit North","type":"exit","x":0,"z":-6.5,"w":12,"d":9,"doors":[{"wall":"s","at":0,"w":2}]},
          {"id":"Radiology","name":"Radiology Lab","type":"lab","x":12,"z":-6.5,"w":12,"d":9,"doors":[{"wall":"s","at":-4,"w":1.6}]},
          {"id":"Hall_Hospital","name":"Hospital Main Corridor","type":"hall","x":0,"z":0,"w":36,"d":4,"walls":["w","e"]}
        ]},
        "navigation_graph": {
          "nodes": [
            {"id":"N_ICU","zone":"ICU_101","pos":[-12,0,6.5],"is_exit":false},
            {"id":"N_SURGERY","zone":"Surgery_102","pos":[12,0,6.5],"is_exit":false},
            {"id":"N_HALL_C","zone":"Hall_Hospital","pos":[0,0,0],"is_exit":false},
            {"id":"N_EXIT_N","zone":"Exit_North","pos":[0,0,-6.5],"is_exit":true}
          ],
          "edges": [
            {"from":"N_ICU","to":"N_HALL_C","weight":8,"blocked":false},
            {"from":"N_SURGERY","to":"N_HALL_C","weight":8,"blocked":false},
            {"from":"N_HALL_C","to":"N_EXIT_N","weight":6.5,"blocked":false}
          ]
        }
      }]
    };
  }

  Map<String, dynamic> _getMallPreset() {
    return {
      "building_id": "BLDG_MALL_CENTRAL",
      "name": "Central Mall Atrium",
      "floors": [{
        "floor_number": 1,
        "size": [44, 28],
        "mesh_data": { "rooms": [
          {"id":"Store_West","name":"Fashion Anchor Store","type":"office","x":-14,"z":7,"w":14,"d":10,"doors":[{"wall":"n","at":4,"w":1.6}]},
          {"id":"Food_Court","name":"Central Food Court","type":"lobby","x":0,"z":7,"w":14,"d":10,"doors":[{"wall":"n","at":0,"w":2}]},
          {"id":"Cinema_Wing","name":"Multiplex Wing","type":"lab","x":14,"z":7,"w":14,"d":10,"doors":[{"wall":"n","at":-4,"w":1.6}]},
          {"id":"Electronics","name":"Tech Superstore","type":"office","x":-14,"z":-7,"w":14,"d":10,"doors":[{"wall":"s","at":4,"w":1.6}]},
          {"id":"Exit_Main","name":"South Plaza Exit","type":"exit","x":0,"z":-7,"w":14,"d":10,"doors":[{"wall":"s","at":0,"w":2}]},
          {"id":"Arcade","name":"Game Arcade","type":"office","x":14,"z":-7,"w":14,"d":10,"doors":[{"wall":"s","at":-4,"w":1.6}]},
          {"id":"Atrium_Hall","name":"Grand Atrium Promenade","type":"hall","x":0,"z":0,"w":42,"d":4,"walls":["w","e"]}
        ]},
        "navigation_graph": {
          "nodes": [
            {"id":"N_FOOD","zone":"Food_Court","pos":[0,0,7],"is_exit":false},
            {"id":"N_STORE","zone":"Store_West","pos":[-14,0,7],"is_exit":false},
            {"id":"N_ATRIUM","zone":"Atrium_Hall","pos":[0,0,0],"is_exit":false},
            {"id":"N_EXIT_MAIN","zone":"Exit_Main","pos":[0,0,-7],"is_exit":true}
          ],
          "edges": [
            {"from":"N_STORE","to":"N_ATRIUM","weight":9,"blocked":false},
            {"from":"N_FOOD","to":"N_ATRIUM","weight":7,"blocked":false},
            {"from":"N_ATRIUM","to":"N_EXIT_MAIN","weight":7,"blocked":false}
          ]
        }
      }]
    };
  }

  void _setMode(DataMode m) {
    setState(() {
      _mode = m;
      _zones.clear();
      _hadFire = false;
      _recompute();
    });
    _sensors.start(m, host: _hostCtrl.text.trim(), cloudUrl: _cloudCtrl.text.trim(), buildingId: _currentBuildingId);
    _pushState();
  }

  void _openConnectionSettingsModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (c) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFF475569),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: const [
                      Icon(Icons.tune, color: Color(0xFF38BDF8), size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Telemetry & Connection Settings',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF8FAFC)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'DATA SOURCE MODE',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF94A3B8), letterSpacing: 1.1),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final m in _allowedModes)
                        ChoiceChip(
                          label: Text(
                            m == DataMode.mock ? 'Mock Data' : (m == DataMode.live ? 'Raspberry Pi' : 'Cloud DB'),
                            style: TextStyle(
                              color: _mode == m ? Colors.black : const Color(0xFFF8FAFC),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          selected: _mode == m,
                          selectedColor: const Color(0xFF10B981),
                          backgroundColor: const Color(0xFF0F172A),
                          onSelected: (_) {
                            setModalState(() => _setMode(m));
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_mode == DataMode.live) ...[
                    TextField(
                      controller: _hostCtrl,
                      style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Raspberry Pi IP Host for $_currentBuildingId',
                        labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0F172A),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF334155))),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'MQTT Topic: building/$_currentBuildingId/sensors/telemetry',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                    ),
                  ],
                  if (_mode == DataMode.cloud) ...[
                    TextField(
                      controller: _cloudCtrl,
                      style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Cloud MongoDB Server Base URL',
                        labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF0F172A),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF334155))),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () {
                        if (_mode == DataMode.live) {
                          _buildingPiHosts[_currentBuildingId] = _hostCtrl.text.trim();
                        }
                        _setMode(_mode);
                        Navigator.pop(context);
                      },
                      icon: const Icon(Icons.bolt, color: Colors.black, size: 18),
                      label: const Text('Apply & Connect', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String get _screenTitle {
    switch (_role) {
      case 'admin':
        return 'Admin Portal';
      case 'rescuer':
        return 'Rescuer Command';
      case 'worker':
      default:
        return 'Civilian Evacuation';
    }
  }

  List<String> get _routeStepNames {
    final f = _floor;
    if (f == null || _route.path.isEmpty) return [];
    final byId = {for (final n in f.nodes) n.id: n};

    final List<String> steps = [];
    for (final id in _route.path) {
      final node = byId[id];
      if (node != null) {
        String cleanZone = node.zone.replaceAll('_', ' ');
        if (cleanZone.startsWith('Room ')) cleanZone = cleanZone;
        steps.add(cleanZone);
      }
    }
    return steps;
  }

  @override
  Widget build(BuildContext context) {
    final fire = _fireZones;
    final nodes = _floor?.nodes ?? [];
    final pathSteps = _routeStepNames;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Column(
          children: [
            // 1. Top Navigation Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.pop(context),
                    child: const Padding(
                      padding: EdgeInsets.all(6.0),
                      child: Icon(Icons.arrow_back_ios_new, size: 18, color: Color(0xFFF8FAFC)),
                    ),
                  ),
                  Text(
                    _screenTitle,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFFF8FAFC)),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF334155), width: 1),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.swap_horiz, size: 16, color: Color(0xFFF8FAFC)),
                    label: const Text('Switch Role', style: TextStyle(fontSize: 11, color: Color(0xFFF8FAFC), fontWeight: FontWeight.w500)),
                  ),
                ],
              ),
            ),

            // 2. Context Sub-Header Bar (Building Selector + Connection Badge)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              decoration: const BoxDecoration(
                color: Color(0xFF1E293B),
                border: Border(
                  bottom: BorderSide(color: Color(0xFF334155), width: 1),
                  top: BorderSide(color: Color(0xFF334155), width: 1),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Left: Building Icon + Compact Dropdown immediately adjacent
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.apartment, color: Color(0xFF38BDF8), size: 18),
                      const SizedBox(width: 6),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isDense: true,
                          value: _loadedBuildings.containsKey(_currentBuildingId) ? _currentBuildingId : null,
                          dropdownColor: const Color(0xFF1E293B),
                          icon: const Icon(Icons.arrow_drop_down, color: Color(0xFF94A3B8)),
                          items: _loadedBuildings.entries.map((e) {
                            final name = (e.value['name'] as String?) ?? e.key;
                            return DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                name,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFF8FAFC)),
                              ),
                            );
                          }).toList(),
                          onChanged: (id) {
                            if (id != null && _loadedBuildings.containsKey(id)) {
                              _setBuilding(_loadedBuildings[id]!);
                            }
                          },
                        ),
                      ),
                    ],
                  ),

                  // Right: Status Pill Badge (opens telemetry settings modal)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _openConnectionSettingsModal(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withAlpha(30),
                        border: Border.all(color: const Color(0xFF10B981).withAlpha(100), width: 1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF10B981),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _mode == DataMode.mock ? 'Mock' : (_mode == DataMode.live ? 'Live' : 'Cloud'),
                            style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (fire.isNotEmpty)
              Container(
                width: double.infinity,
                color: const Color(0xFFDC2626),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'HAZARD ALERT: FIRE IN ${fire.join(', ').toUpperCase()}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 0.5),
                      ),
                    ),
                  ],
                ),
              ),

            // 3. 3D Interactive Viewport (55% Height)
            Expanded(
              flex: 55,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: WebViewWidget(controller: _web),
                  ),

                  // Floating Glassmorphic Viewport Controls (Top Right: top 16px, right 16px, 8px gap)
                  Positioned(
                    top: 16,
                    right: 16,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: _toggleCutaway,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B).withAlpha(220),
                              border: Border.all(color: const Color(0xFF334155), width: 1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.layers_outlined, size: 14, color: Color(0xFFF8FAFC)),
                                const SizedBox(width: 5),
                                Text(
                                  _isCutaway ? 'Cutaway: On' : 'Cutaway',
                                  style: const TextStyle(fontSize: 11, color: Color(0xFFF8FAFC), fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _resetView,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B).withAlpha(220),
                              border: Border.all(color: const Color(0xFF334155), width: 1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.center_focus_strong_outlined, size: 14, color: Color(0xFFF8FAFC)),
                                SizedBox(width: 5),
                                Text(
                                  'Reset',
                                  style: TextStyle(fontSize: 11, color: Color(0xFFF8FAFC), fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 4. Bottom Action Sheet (45% Height - Rounded top corners 24px)
            Expanded(
              flex: 45,
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xFF1E293B),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border(
                    top: BorderSide(color: Color(0xFF334155), width: 1),
                    left: BorderSide(color: Color(0xFF334155), width: 1),
                    right: BorderSide(color: Color(0xFF334155), width: 1),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag handle at top
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFF475569),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Header Tracked Micro-Label
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _role == 'rescuer' ? 'TACTICAL RESCUE ROUTE' : 'SAFEST EVACUATION ROUTE',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF94A3B8),
                            letterSpacing: 1.2,
                          ),
                        ),
                        if (_danger)
                          const Text(
                            'HAZARD NEAR ROUTE',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFF59E0B)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Location Selector Pill (Available for Workers / Civilians)
                    if (_role != 'rescuer' && nodes.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF334155), width: 1),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.location_on, color: Color(0xFF38BDF8), size: 18),
                            const SizedBox(width: 8),
                            const Text('My Location: ', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                            Expanded(
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  isExpanded: true,
                                  dropdownColor: const Color(0xFF0F172A),
                                  value: nodes.any((n) => n.id == _myNode) ? _myNode : nodes.first.id,
                                  style: const TextStyle(color: Color(0xFFF8FAFC), fontSize: 13, fontWeight: FontWeight.w600),
                                  items: nodes.where((n) => !n.isExit).map((n) {
                                    return DropdownMenuItem(
                                      value: n.id,
                                      child: Text(n.zone.replaceAll('_', ' ')),
                                    );
                                  }).toList(),
                                  onChanged: (v) => setState(() {
                                    _myNode = v!;
                                    _recompute();
                                    _pushState();
                                  }),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),

                    // Route Stepper Visualization
                    if (pathSteps.isNotEmpty) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (int i = 0; i < pathSteps.length; i++) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: (i == pathSteps.length - 1) ? const Color(0xFF064E3B) : const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: (i == pathSteps.length - 1) ? const Color(0xFF10B981) : const Color(0xFF334155),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  pathSteps[i],
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: (i == pathSteps.length - 1) ? const Color(0xFF10B981) : const Color(0xFFF8FAFC),
                                  ),
                                ),
                              ),
                              if (i < pathSteps.length - 1)
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6.0),
                                  child: Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 16,
                                    color: const Color(0xFF10B981),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Estimated: ${_route.path.length * 15} sec • ${(_route.path.length * 12)}m total distance',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                      ),
                    ] else
                      const Text('No active path required', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),

                    const Spacer(),

                    // Admin ONLY Custom Building Upload & Emergency Broadcast Actions
                    if (_role == 'admin') ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Color(0xFF334155)),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                ),
                                onPressed: _uploadBuilding,
                                icon: const Icon(Icons.upload_file, size: 16, color: Color(0xFF38BDF8)),
                                label: const Text('Upload 3D Model', style: TextStyle(fontSize: 11, color: Color(0xFFF8FAFC))),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Color(0xFFDC2626)),
                                  backgroundColor: const Color(0x33DC2626),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                ),
                                onPressed: () => setState(() => _addLog('Manual alert broadcast triggered')),
                                icon: const Icon(Icons.warning, size: 16, color: Color(0xFFEF4444)),
                                label: const Text('Emergency Broadcast', style: TextStyle(fontSize: 11, color: Color(0xFFEF4444))),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // 5. Bottom Status Bar (2-Column Footer)
                    Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF334155), width: 1),
                      ),
                      child: Row(
                        children: [
                          // Left Column: Radar
                          Expanded(
                            child: Row(
                              children: [
                                Icon(
                                  _totalPeople > 0 ? Icons.radar : Icons.check_circle_outline,
                                  size: 16,
                                  color: const Color(0xFF10B981),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _totalPeople > 0 ? 'Radar: $_totalPeople detected' : 'Radar: Clear',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFF8FAFC)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Vertical Divider
                          Container(
                            width: 1,
                            height: 20,
                            color: const Color(0xFF334155),
                          ),

                          // Right Column: Sensors
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Icon(
                                  Icons.sensors,
                                  size: 16,
                                  color: fire.isNotEmpty ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    fire.isNotEmpty ? 'Sensors: Fire Warning' : 'Sensors: Normal',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: fire.isNotEmpty ? const Color(0xFFEF4444) : const Color(0xFFF8FAFC),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _sensors.dispose();
    _hostCtrl.dispose();
    _fireNumCtrl.dispose();
    _cloudCtrl.dispose();
    super.dispose();
  }
}
