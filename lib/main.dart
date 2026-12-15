import 'dart:async';
import 'dart:convert';

import 'package:flutter_litert/flutter_litert.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartHomeApp());
}

class SmartHomeApp extends StatelessWidget {
  const SmartHomeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SmartHome AI Guardian',
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7F8),
      ),
      home: const DashboardPage(),
    );
  }
}

class SensorSnapshot {
  const SensorSnapshot({
    required this.time,
    required this.temperature,
    required this.vibration,
    required this.voltage,
    required this.current,
    required this.score,
    required this.warning,
  });

  final DateTime time;
  final double temperature;
  final double vibration;
  final double voltage;
  final double current;
  final double score;
  final bool warning;
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  static const String brokerHost = '10.0.2.2'; // Android emulator -> host PC
  static const int brokerPort = 1883;
  static const String sensorTopic = 'smarthome/sensors';
  static const double fallbackThreshold = 0.5;
  static const int maxHistory = 50;
  static const int maxChartPoints = 30;

  Interpreter? _interpreter;
  MqttServerClient? _mqttClient;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _mqttSubscription;
  Timer? _reconnectTimer;
  bool _connecting = false;
  bool _disposed = false;

  String aiStatus = 'Loading AI model…';
  String mqttStatus = 'Connecting to MQTT…';
  String predictionResult = 'Waiting for sensor data…';
  String lastUpdated = 'No readings received yet';
  String? lastError;

  Map<String, dynamic>? _normalization;
  double _threshold = fallbackThreshold;
  double temperature = 28.0;
  double vibration = 0.035;
  double voltage = 5.0;
  double current = 0.22;
  double? anomalyScore;

  final List<SensorSnapshot> _history = [];
  final List<double> _temperaturePoints = [];
  final List<double> _vibrationPoints = [];

  bool get _isConnected =>
      _mqttClient?.connectionStatus?.state == MqttConnectionState.connected;

  bool get _isWarning => anomalyScore != null && anomalyScore! >= _threshold;

  @override
  void initState() {
    super.initState();
    loadModel();
    connectMqtt();
  }

  Future<void> loadModel() async {
    try {
      final jsonString = await rootBundle.loadString('assets/normalization.json');
      final norm = jsonDecode(jsonString) as Map<String, dynamic>;
      final interpreter = await Interpreter.fromAsset('assets/appliance_anomaly.tflite');
      final thresholdValue = norm['demo_threshold'];

      if (_disposed || !mounted) {
        interpreter.close();
        return;
      }

      setState(() {
        _interpreter = interpreter;
        _normalization = norm;
        if (thresholdValue is num) _threshold = thresholdValue.toDouble();
        aiStatus = 'AI model loaded successfully';
      });
      if (lastUpdated != 'No readings received yet') runPrediction();
    } catch (e) {
      if (!mounted) return;
      setState(() => aiStatus = 'Model loading failed: $e');
    }
  }

  Future<void> connectMqtt() async {
    if (_connecting || _disposed) return;
    _connecting = true;
    _reconnectTimer?.cancel();

    final client = MqttServerClient.withPort(
      brokerHost,
      'guardian_${DateTime.now().millisecondsSinceEpoch}',
      brokerPort,
    );
    _mqttClient = client;
    client.keepAlivePeriod = 30;
    client.connectTimeoutPeriod = 5000;
    client.autoReconnect = false;
    client.logging(on: false);
    client.onConnected = () {
      if (!mounted) return;
      setState(() => mqttStatus = 'Connected to MQTT broker');
    };
    client.onDisconnected = () {
      if (!mounted) return;
      setState(() => mqttStatus = 'Disconnected — retry scheduled');
      _scheduleReconnect();
    };

    try {
      await client.connect();
      if (_disposed) {
        client.disconnect();
        return;
      }
      if (client.connectionStatus?.state != MqttConnectionState.connected) {
        client.disconnect();
        _scheduleReconnect();
        return;
      }
      client.subscribe(sensorTopic, MqttQos.atLeastOnce);
      await _mqttSubscription?.cancel();
      _mqttSubscription = client.updates?.listen(_handleMqttMessages);
      if (mounted) setState(() => mqttStatus = 'Connected • listening to $sensorTopic');
    } catch (e) {
      if (mounted) setState(() => mqttStatus = 'Connection failed: $e');
      _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  void _scheduleReconnect() {
    if (_disposed || _reconnectTimer?.isActive == true) return;
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (!_disposed) connectMqtt();
    });
  }

  void _handleMqttMessages(List<MqttReceivedMessage<MqttMessage>> messages) {
    for (final received in messages) {
      try {
        final publish = received.payload as MqttPublishMessage;
        final payload = MqttPublishPayload.bytesToStringAsString(publish.payload.message);
        final data = jsonDecode(payload) as Map<String, dynamic>;
        final t = _number(data, 'temperature_c');
        final v = _number(data, 'vibration_g');
        final volts = _number(data, 'voltage_v');
        final amps = _number(data, 'current_a');
        if ([t, v, volts, amps].any((value) => value == null)) {
          throw const FormatException('Required sensor values are missing or invalid');
        }
        if (!mounted) return;
        setState(() {
          temperature = t!;
          vibration = v!;
          voltage = volts!;
          current = amps!;
          lastUpdated = DateTime.now().toLocal().toString().substring(0, 19);
          lastError = null;
          _addBounded(_temperaturePoints, temperature, maxChartPoints);
          _addBounded(_vibrationPoints, vibration, maxChartPoints);
        });
        runPrediction();
      } catch (e) {
        if (mounted) setState(() => lastError = 'Sensor message error: $e');
      }
    }
  }

  double? _number(Map<String, dynamic> data, String key) {
    final value = data[key];
    return value is num ? value.toDouble() : null;
  }

  void _addBounded(List<double> list, double value, int limit) {
    list.add(value);
    if (list.length > limit) list.removeAt(0);
  }

  void runPrediction() {
    final interpreter = _interpreter;
    final norm = _normalization;
    if (interpreter == null || norm == null) return;

    try {
      final mean = (norm['mean'] as List).map((e) => (e as num).toDouble()).toList();
      final std = (norm['std'] as List).map((e) => (e as num).toDouble()).toList();
      if (mean.length != 4 || std.length != 4 || std.any((value) => value == 0)) {
        throw const FormatException('Normalization file must contain four valid means and standard deviations');
      }
      final readings = [temperature, vibration, voltage, current];
      final normalized = List.generate(4, (i) => (readings[i] - mean[i]) / std[i]);
      final output = [[0.0]];
      interpreter.run([normalized], output);
      final score = output[0][0].clamp(0.0, 1.0).toDouble();
      final warning = score >= _threshold;
      final snapshot = SensorSnapshot(
        time: DateTime.now(), temperature: temperature, vibration: vibration,
        voltage: voltage, current: current, score: score, warning: warning,
      );
      final previousWarning = _isWarning;
      if (!mounted) return;
      setState(() {
        anomalyScore = score;
        predictionResult = 'Demo anomaly score: ${(score * 100).toStringAsFixed(1)}%';
        _history.insert(0, snapshot);
        if (_history.length > maxHistory) _history.removeLast();
      });
      if (warning != previousWarning) {
        final message = warning
            ? 'Elevated demo anomaly score detected.'
            : 'Demo anomaly score returned below threshold.';
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
      }
    } catch (e) {
      if (mounted) setState(() => predictionResult = 'Prediction failed: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _mqttSubscription?.cancel();
    _mqttClient?.disconnect();
    _interpreter?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final power = voltage * current;
    final warning = _isWarning;
    final statusColor = anomalyScore == null ? Colors.grey : warning ? Colors.orange : Colors.green;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SmartHome AI Guardian'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Reconnect MQTT',
            onPressed: _isConnected || _connecting ? null : connectMqtt,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (!_isConnected) await connectMqtt();
          runPrediction();
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Home Monitoring Dashboard', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            const Text('Live monitoring • Demo / simulated sensor mode'),
            const SizedBox(height: 14),
            _statusBanner(statusColor),
            const SizedBox(height: 12),
            _sectionTitle('Sensor readings'),
            GridView.count(
              crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.55,
              children: [
                _metricCard('Temperature', '${temperature.toStringAsFixed(1)} °C', Icons.thermostat, Colors.deepOrange),
                _metricCard('Vibration', '${vibration.toStringAsFixed(3)} g', Icons.vibration, Colors.indigo),
                _metricCard('Voltage', '${voltage.toStringAsFixed(2)} V', Icons.electric_bolt, Colors.amber.shade800),
                _metricCard('Current', '${current.toStringAsFixed(2)} A', Icons.electrical_services, Colors.teal),
              ],
            ),
            const SizedBox(height: 10),
            _metricCard('Power usage', '${power.toStringAsFixed(2)} W', Icons.bolt, Colors.purple),
            const SizedBox(height: 18),
            _sectionTitle('AI monitoring'),
            Card(child: ListTile(
              leading: const Icon(Icons.memory), title: const Text('AI model status'), subtitle: Text(aiStatus),
              trailing: Icon(_interpreter == null ? Icons.hourglass_empty : Icons.check_circle, color: _interpreter == null ? Colors.grey : Colors.green),
            )),
            Card(child: ListTile(
              leading: Icon(warning ? Icons.warning_amber_rounded : Icons.analytics, color: statusColor),
              title: const Text('Automatic AI prediction'), subtitle: Text(predictionResult),
              trailing: anomalyScore == null ? null : Text('${(anomalyScore! * 100).toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.bold)),
            )),
            Card(child: ListTile(
              leading: Icon(warning ? Icons.warning : Icons.check_circle, color: statusColor),
              title: const Text('Automatic alert status'),
              subtitle: Text(anomalyScore == null ? 'Waiting for prediction…' : warning ? 'WARNING • Elevated demo anomaly score' : 'NORMAL • Below demo threshold'),
            )),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: _interpreter == null ? null : runPrediction,
              icon: const Icon(Icons.play_arrow), label: const Text('Run AI prediction'),
            )),
            const SizedBox(height: 18),
            _sectionTitle('Recent sensor trends'),
            _chartCard('Temperature trend', _temperaturePoints, '°C'),
            _chartCard('Vibration trend', _vibrationPoints, 'g'),
            const SizedBox(height: 18),
            _sectionTitle('Alert history'),
            if (_history.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No predictions recorded yet. History appears when sensor data arrives.')))
            else ..._history.take(12).map(_historyCard),
            if (_history.length > 12)
              Align(alignment: Alignment.centerRight, child: TextButton(
                onPressed: _showAllHistory, child: Text('View all ${_history.length} records'),
              )),
            const SizedBox(height: 16),
            Card(child: Column(children: [
              ListTile(leading: Icon(Icons.cloud_sync, color: _isConnected ? Colors.green : Colors.orange), title: const Text('MQTT connection'), subtitle: Text(mqttStatus)),
              const Divider(height: 1),
              ListTile(leading: const Icon(Icons.update), title: const Text('Last sensor update'), subtitle: Text(lastUpdated)),
              if (lastError != null) ListTile(leading: const Icon(Icons.error_outline, color: Colors.orange), title: const Text('Message status'), subtitle: Text(lastError!)),
            ])),
            const SizedBox(height: 12),
            const Text('Demo model output is an experimental anomaly score, not a fault probability or appliance diagnosis. Synthetic-data training and simulated readings are not real-world validation.', style: TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 18),
            const Center(child: Text('ESP32 • MQTT • Flutter • On-device AI', style: TextStyle(fontWeight: FontWeight.w600))),
          ],
        ),
      ),
    );
  }

  Widget _statusBanner(Color color) => Card(
    color: color.withValues(alpha: 0.10),
    child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
      Icon(_isConnected ? Icons.wifi : Icons.wifi_off, color: _isConnected ? Colors.green : Colors.orange),
      const SizedBox(width: 10), Expanded(child: Text(_isConnected ? 'Sensor stream connected' : 'Waiting for MQTT sensor stream', style: const TextStyle(fontWeight: FontWeight.w600))),
      if (_connecting) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
    ])),
  );

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
  );

  Widget _metricCard(String title, String value, IconData icon, Color color) => Card(
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: Row(children: [
      Icon(icon, color: color, size: 27), const SizedBox(width: 10),
      Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 4), Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
      ])),
    ])),
  );

  Widget _chartCard(String title, List<double> values, String unit) => Card(
    child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      SizedBox(height: 105, width: double.infinity, child: values.length < 2
        ? const Center(child: Text('Waiting for more readings…'))
        : CustomPaint(painter: _TrendPainter(values))),
      if (values.isNotEmpty) Text('Latest: ${values.last.toStringAsFixed(2)} $unit', style: const TextStyle(fontSize: 12, color: Colors.black54)),
    ])),
  );

  Widget _historyCard(SensorSnapshot item) {
    final color = item.warning ? Colors.orange : Colors.green;
    final time = '${item.time.hour.toString().padLeft(2, '0')}:${item.time.minute.toString().padLeft(2, '0')}:${item.time.second.toString().padLeft(2, '0')}';
    return Card(child: ListTile(
      dense: true,
      leading: Icon(item.warning ? Icons.warning_amber : Icons.check_circle_outline, color: color),
      title: Text(item.warning ? 'WARNING • ${(item.score * 100).toStringAsFixed(1)}%' : 'NORMAL • ${(item.score * 100).toStringAsFixed(1)}%'),
      subtitle: Text('$time  |  ${item.temperature.toStringAsFixed(1)} °C  |  ${item.vibration.toStringAsFixed(3)} g\n${item.voltage.toStringAsFixed(2)} V  |  ${item.current.toStringAsFixed(2)} A'),
      isThreeLine: true,
    ));
  }

  void _showAllHistory() {
    showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (context) => SafeArea(
      child: SizedBox(height: MediaQuery.of(context).size.height * 0.75, child: Column(children: [
        const Padding(padding: EdgeInsets.all(16), child: Text('Alert history (latest 50)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        Expanded(child: ListView(children: _history.map(_historyCard).toList())),
      ])),
    ));
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.width <= 0 || size.height <= 0) return;
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final range = (maxValue - minValue).abs() < 0.000001 ? 1.0 : maxValue - minValue;
    final line = Paint()..color = const Color(0xFF00897B)..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    final grid = Paint()..color = Colors.black12..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - ((values[i] - minValue) / range * (size.height - 12)) - 6;
      if (i == 0) { path.moveTo(x, y); } else { path.lineTo(x, y); }
    }
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) => oldDelegate.values != values;
}
