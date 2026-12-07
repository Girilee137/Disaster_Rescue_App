import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

enum DataMode { mock, live, cloud }

class SensorService {
  final _ctrl = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get stream => _ctrl.stream;
  final ValueNotifier<String> status = ValueNotifier('Idle');
  Timer? _timer;
  MqttServerClient? _mqtt;

  void start(DataMode mode, {String host = '', String cloudUrl = '', String buildingId = ''}) {
    stop();
    switch (mode) {
      case DataMode.mock:
        _startMock(buildingId: buildingId);
      case DataMode.live:
        _connect(host, buildingId: buildingId);
      case DataMode.cloud:
        _startCloud(cloudUrl, buildingId: buildingId);
    }
  }

  void stop() {
    _timer?.cancel();
    _mqtt?.disconnect();
    _mqtt = null;
  }

  // 12-step loop: calm -> fire in Room_204 -> spreads to Hall_1 -> clear (with HLK-LD2410C human presence radar data)
  void _startMock({String buildingId = ''}) {
    status.value = 'Mock simulator running ${buildingId.isNotEmpty ? "[$buildingId]" : ""}';
    int t = 0;
    void step() {
      final p = t++ % 12;
      for (final zone in ['Room_204', 'Room_202', 'Hall_1', 'Hall_2']) {
        final flame = (zone == 'Room_204' && p >= 2 && p <= 9) || (zone == 'Hall_1' && p >= 6 && p <= 9);
        final smoky = (zone == 'Hall_1' && (p == 4 || p == 5)) || (zone == 'Room_202' && p >= 7 && p <= 9);
        
        // HLK-LD2410C Radar detection state
        final human = (zone == 'Room_204' && p >= 2 && p <= 9) ||
            (zone == 'Room_202' && p <= 8) ||
            (zone == 'Hall_1' && p >= 3 && p <= 6);
        final count = (zone == 'Room_204' && human) ? 2 : (human ? 1 : 0);
        final dist = human ? (zone == 'Room_204' ? 180.0 : (zone == 'Room_202' ? 220.0 : 140.0)) : 0.0;

        _ctrl.add({
          'building_id': buildingId.isNotEmpty ? buildingId : 'BLDG_TECH_PARK',
          'node_id': 'SIM_$zone',
          'zone': zone,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'sensors': {
            'smoke_ppm': flame ? 520 : (smoky ? 180 : 35),
            'flame_detected': flame,
            'human_presence': human,
            'people_count': count,
            'target_distance_cm': dist,
            'ld2410c': {
              'presence_detected': human,
              'people_count': count,
              'target_distance_cm': dist,
              'moving_target_distance_cm': dist,
              'static_target_distance_cm': dist + 15
            }
          },
        });
      }
    }

    step();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => step());
  }

  Future<void> _connect(String host, {String buildingId = ''}) async {
    status.value = 'Connecting to Pi at $host ${buildingId.isNotEmpty ? "[$buildingId]" : ""}...';
    final c = MqttServerClient(host, 'flutter_${DateTime.now().millisecondsSinceEpoch}');
    c.port = 1883;
    c.keepAlivePeriod = 20;
    c.logging(on: false);
    c.connectTimeoutPeriod = 5000;
    c.autoReconnect = true;
    c.onDisconnected = () => status.value = 'Disconnected from broker';
    c.onAutoReconnected = () => status.value = 'Reconnected to Raspberry Pi';
    try {
      await c.connect();
    } catch (e) {
      c.disconnect();
      status.value = 'Connection failed: $e';
      return;
    }
    _mqtt = c;
    status.value = 'Connected to Pi ${buildingId.isNotEmpty ? "[$buildingId]" : ""}';
    final topic = buildingId.isNotEmpty ? 'building/$buildingId/sensors/telemetry' : 'building/+/sensors/telemetry';
    c.subscribe(topic, MqttQos.atLeastOnce);
    c.subscribe('building/sensors/telemetry', MqttQos.atLeastOnce);
    c.updates!.listen((msgs) {
      for (final m in msgs) {
        try {
          final rec = m.payload as MqttPublishMessage;
          final raw = MqttPublishPayload.bytesToStringAsString(rec.payload.message);
          _ctrl.add(jsonDecode(raw) as Map<String, dynamic>);
        } catch (_) {}
      }
    });
  }

  // Rescuers are outside the building: they read the latest zone data the Pi uploaded to MongoDB Atlas
  // (through the backend API), by polling every 3 seconds.
  void _startCloud(String baseUrl, {String buildingId = ''}) {
    status.value = 'Connecting to cloud DB ${buildingId.isNotEmpty ? "[$buildingId]" : ""}...';
    Future<void> poll() async {
      try {
        final queryParam = buildingId.isNotEmpty ? '?building_id=$buildingId' : '';
        final r = await http.get(Uri.parse('$baseUrl/api/zones/latest$queryParam')).timeout(const Duration(seconds: 5));
        if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
        final list = jsonDecode(r.body) as List;
        for (final d in list) {
          _ctrl.add(d as Map<String, dynamic>);
        }
        final t = DateTime.now();
        status.value = 'Cloud DB updated ${t.hour}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
      } catch (e) {
        status.value = 'Cloud unreachable: $e';
      }
    }

    poll();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => poll());
  }

  void dispose() {
    stop();
    _ctrl.close();
  }
}
