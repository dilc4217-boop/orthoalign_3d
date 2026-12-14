
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const OrthoAlignCloudApp());
}

class OrthoAlignCloudApp extends StatelessWidget {
  const OrthoAlignCloudApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OrthoAlign 3D Cloud AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        primaryColor: const Color(0xFF00E5FF),
        cardColor: const Color(0xFF161B22),
      ),
      home: const InsoleSimulatorScreen(),
    );
  }
}

class FootData {
  final String side;
  double footLength;
  double archLength;
  double met1ToHeel;
  double met5ToHeel;
  double hcToHeel;
  double forefootWidth;
  double initialHeelAngle;

  double heelWedge;
  double archHeight;
  double heelLift;
  double metPad;

  FootData({
    required this.side,
    required this.footLength,
    required this.archLength,
    required this.met1ToHeel,
    required this.met5ToHeel,
    required this.hcToHeel,
    required this.forefootWidth,
    required this.initialHeelAngle,
    this.heelWedge = 0.0,
    this.archHeight = 0.0,
    this.heelLift = 0.0,
    this.metPad = 0.0,
  });

  double get currentHeelAngle {
    double wedgeCorrection = (math.atan(heelWedge / 50.0) * (180 / math.pi));
    double archCorrection = archHeight * 0.28;
    return initialHeelAngle + wedgeCorrection + archCorrection;
  }

  double get currentLegTilt => currentHeelAngle * 0.65;
}

class InsoleSimulatorScreen extends StatefulWidget {
  const InsoleSimulatorScreen({super.key});

  @override
  State<InsoleSimulatorScreen> createState() => _InsoleSimulatorScreenState();
}

class _InsoleSimulatorScreenState extends State<InsoleSimulatorScreen> {
  String apiKey = "";
  String patientName = "LEO PRASEED";
  String patientId = "KOZ11231";
  String aiDiagnosis = "Ready: Pre-loaded USOL 3D Scan data. Upload screen photo for Cloud AI analysis.";
  String selectedSide = "L";
  bool isAnalyzing = false;

  late FootData leftFoot;
  late FootData rightFoot;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadApiKey();
    leftFoot = FootData(
      side: 'L',
      footLength: 229.1,
      archLength: 164.2,
      met1ToHeel: 164.4,
      met5ToHeel: 144.0,
      hcToHeel: 29.2,
      forefootWidth: 83.1,
      initialHeelAngle: -7.5,
    );
    rightFoot = FootData(
      side: 'R',
      footLength: 235.6,
      archLength: 168.9,
      met1ToHeel: 169.2,
      met5ToHeel: 148.7,
      hcToHeel: 30.4,
      forefootWidth: 86.5,
      initialHeelAngle: -6.2,
    );
  }

  Future<void> _loadApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      apiKey = prefs.getString('gemini_api_key') ?? "";
    });
  }

  Future<void> _saveApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gemini_api_key', key.trim());
    setState(() => apiKey = key.trim());
  }

  FootData get activeFoot => selectedSide == 'L' ? leftFoot : rightFoot;

  void _openApiKeyDialog() {
    final controller = TextEditingController(text: apiKey);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        title: const Text('Gemini Cloud AI API Key', style: TextStyle(fontSize: 16)),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Paste AIzaSy... key here',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00E5FF), foregroundColor: Colors.black),
            onPressed: () {
              _saveApiKey(controller.text);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Cloud AI API Key Saved!')),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _importUslFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles();
    if (result != null && result.files.isNotEmpty) {
      String fileName = result.files.first.name.replaceAll('.usl', '');
      List<String> parts = fileName.split('_');
      setState(() {
        if (parts.isNotEmpty) patientName = parts[0];
        if (parts.length > 1) patientId = parts[1];
      });
    }
  }

  void _showCloudScanOptions() {
    if (apiKey.isEmpty) {
      _openApiKeyDialog();
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF161B22),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF00E5FF)),
              title: const Text('Capture USOL Monitor Photo (Cloud AI)'),
              onTap: () {
                Navigator.pop(ctx);
                _analyzeWithCloudAI(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF00E676)),
              title: const Text('Upload USOL Report from Gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _analyzeWithCloudAI(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _analyzeWithCloudAI(ImageSource source) async {
    final XFile? image = await _picker.pickImage(source: source, imageQuality: 90);
    if (image == null) return;

    setState(() => isAnalyzing = true);

    try {
      final model = GenerativeModel(
        model: 'gemini-2.5-flash',
        apiKey: apiKey,
        generationConfig: GenerationConfig(responseMimeType: 'application/json'),
      );

      final imageBytes = await File(image.path).readAsBytes();
      const prompt = '''
Analyze this USOL 3D Foot Scan report image (note: the monitor photo may be rotated 90 degrees).
Extract all Left (L) and Right (R) measurements in mm, estimate initial calcaneal/heel tilt angle in degrees from the rear heel view (negative = pronation/inward tilt, positive = supination), and recommend insole corrections to bring heel alignment to 0 degrees neutral.
Return ONLY valid JSON with this exact schema:
{
  "patientName": "string",
  "patientId": "string",
  "diagnosis": "short clinical summary string",
  "left": {
    "footLength": 229.1,
    "archLength": 164.2,
    "met1ToHeel": 164.4,
    "met5ToHeel": 144.0,
    "hcToHeel": 29.2,
    "forefootWidth": 83.1,
    "initialHeelAngle": -7.5,
    "recHeelWedge": 4.5,
    "recArchHeight": 8.0,
    "recHeelLift": 5.0,
    "recMetPad": 3.0
  },
  "right": {
    "footLength": 235.6,
    "archLength": 168.9,
    "met1ToHeel": 169.2,
    "met5ToHeel": 148.7,
    "hcToHeel": 30.4,
    "forefootWidth": 86.5,
    "initialHeelAngle": -6.2,
    "recHeelWedge": 3.5,
    "recArchHeight": 8.0,
    "recHeelLift": 0.0,
    "recMetPad": 3.0
  }
}
''';

      final response = await model.generateContent([
        Content.multi([
          TextPart(prompt),
          DataPart('image/jpeg', imageBytes),
        ])
      ]);

      if (response.text != null) {
        final data = jsonDecode(response.text!);
        final l = data['left'];
        final r = data['right'];

        setState(() {
          patientName = data['patientName'] ?? patientName;
          patientId = data['patientId'] ?? patientId;
          aiDiagnosis = data['diagnosis'] ?? "Cloud AI Analysis Complete";

          leftFoot
            ..footLength = (l['footLength'] as num).toDouble()
            ..archLength = (l['archLength'] as num).toDouble()
            ..met1ToHeel = (l['met1ToHeel'] as num).toDouble()
            ..met5ToHeel = (l['met5ToHeel'] as num).toDouble()
            ..hcToHeel = (l['hcToHeel'] as num).toDouble()
            ..forefootWidth = (l['forefootWidth'] as num).toDouble()
            ..initialHeelAngle = (l['initialHeelAngle'] as num).toDouble()
            ..heelWedge = (l['recHeelWedge'] as num).toDouble().clamp(-6.0, 6.0)
            ..archHeight = (l['recArchHeight'] as num).toDouble().clamp(0.0, 18.0)
            ..heelLift = (l['recHeelLift'] as num).toDouble().clamp(0.0, 15.0)
            ..metPad = (l['recMetPad'] as num).toDouble().clamp(0.0, 8.0);

          rightFoot
            ..footLength = (r['footLength'] as num).toDouble()
            ..archLength = (r['archLength'] as num).toDouble()
            ..met1ToHeel = (r['met1ToHeel'] as num).toDouble()
            ..met5ToHeel = (r['met5ToHeel'] as num).toDouble()
            ..hcToHeel = (r['hcToHeel'] as num).toDouble()
            ..forefootWidth = (r['forefootWidth'] as num).toDouble()
            ..initialHeelAngle = (r['initialHeelAngle'] as num).toDouble()
            ..heelWedge = (r['recHeelWedge'] as num).toDouble().clamp(-6.0, 6.0)
            ..archHeight = (r['recArchHeight'] as num).toDouble().clamp(0.0, 18.0)
            ..heelLift = (r['recHeelLift'] as num).toDouble().clamp(0.0, 15.0)
            ..metPad = (r['recMetPad'] as num).toDouble().clamp(0.0, 8.0);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cloud AI Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => isAnalyzing = false);
    }
  }

  void _autoAlignNeutral() {
    setState(() {
      for (var foot in [leftFoot, rightFoot]) {
        foot.archHeight = 8.0;
        double remainingAngle = -foot.initialHeelAngle - (foot.archHeight * 0.28);
        double neededWedge = math.tan(remainingAngle * math.pi / 180) * 50.0;
        foot.heelWedge = neededWedge.clamp(-6.0, 6.0);
        foot.metPad = 3.0;
      }
      double diff = (rightFoot.footLength - leftFoot.footLength).abs();
      if (leftFoot.footLength < rightFoot.footLength) {
        leftFoot.heelLift = (diff * 0.75).clamp(0.0, 15.0);
        rightFoot.heelLift = 0.0;
      } else {
        rightFoot.heelLift = (diff * 0.75).clamp(0.0, 15.0);
        leftFoot.heelLift = 0.0;
      }
    });
  }

  void _resetAll() {
    setState(() {
      for (var foot in [leftFoot, rightFoot]) {
        foot.heelWedge = 0.0;
        foot.archHeight = 0.0;
        foot.heelLift = 0.0;
        foot.metPad = 0.0;
      }
    });
  }

  Color _getStatusColor(double angle) {
    if (angle.abs() <= 1.5) return const Color(0xFF00E676);
    if (angle.abs() <= 4.0) return const Color(0xFFFFAB00);
    return const Color(0xFFFF5252);
  }

  String _getStatusText(double angle) {
    if (angle.abs() <= 1.5) return "NEUTRAL ALIGNED";
    if (angle < -1.5) return "OVER-PRONATION";
    return "SUPINATION";
  }

  @override
  Widget build(BuildContext context) {
    final foot = activeFoot;
    final angle = foot.currentHeelAngle;
    final statusColor = _getStatusColor(angle);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF161B22),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('OrthoAlign 3D • Cloud AI', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text('$patientName | ID: $patientId', style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.vpn_key, color: apiKey.isEmpty ? Colors.redAccent : const Color(0xFF00E676)),
            tooltip: 'Set Gemini API Key',
            onPressed: _openApiKeyDialog,
          ),
          IconButton(
            icon: const Icon(Icons.upload_file, color: Colors.white70),
            tooltip: 'Import .USL File',
            onPressed: _importUslFile,
          ),
          IconButton(
            icon: const Icon(Icons.auto_fix_high, color: Color(0xFF00E676)),
            tooltip: 'Auto-Align Neutral',
            onPressed: _autoAlignNeutral,
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.orangeAccent),
            tooltip: 'Reset',
            onPressed: _resetAll,
          ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00E5FF),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.cloud_upload, size: 20),
                    label: const Text('ANALYZE USOL REPORT WITH CLOUD AI',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    onPressed: _showCloudScanOptions,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.psychology, color: Color(0xFF00E5FF), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(aiDiagnosis, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _sideButton('L', 'LEFT (${leftFoot.footLength.toStringAsFixed(1)} mm)')),
                    const SizedBox(width: 10),
                    Expanded(child: _sideButton('R', 'RIGHT (${rightFoot.footLength.toStringAsFixed(1)} mm)')),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 270,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: statusColor.withOpacity(0.5), width: 1.5),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('REAR HEEL & TIBIA AXIS', style: TextStyle(fontSize: 11, color: Colors.grey)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${angle.toStringAsFixed(1)}° • ${_getStatusText(angle)}',
                              style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: LegAlignmentPainter(
                            heelAngleDeg: angle,
                            legTiltDeg: foot.currentLegTilt,
                            heelWedgeMm: foot.heelWedge,
                            heelLiftMm: foot.heelLift,
                            isLeft: selectedSide == 'L',
                            statusColor: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildSliderCard(
                  title: 'Medial / Lateral Heel Wedge',
                  subtitle: foot.heelWedge >= 0 ? 'Medial Support (Inward)' : 'Lateral Support (Outward)',
                  value: foot.heelWedge,
                  min: -6.0,
                  max: 6.0,
                  unit: 'mm',
                  activeColor: const Color(0xFF00E5FF),
                  onChanged: (val) => setState(() => foot.heelWedge = val),
                ),
                _buildSliderCard(
                  title: 'Medial Arch Support Height',
                  subtitle: 'Arch Length: ${foot.archLength.toStringAsFixed(1)} mm',
                  value: foot.archHeight,
                  min: 0.0,
                  max: 18.0,
                  unit: 'mm',
                  activeColor: const Color(0xFF00E676),
                  onChanged: (val) => setState(() => foot.archHeight = val),
                ),
                _buildSliderCard(
                  title: 'Heel Lift (Length Balance)',
                  subtitle: 'L/R Diff: ${(rightFoot.footLength - leftFoot.footLength).abs().toStringAsFixed(1)} mm',
                  value: foot.heelLift,
                  min: 0.0,
                  max: 15.0,
                  unit: 'mm',
                  activeColor: Colors.amberAccent,
                  onChanged: (val) => setState(() => foot.heelLift = val),
                ),
                _buildSliderCard(
                  title: 'Metatarsal Dome / Pad',
                  subtitle:
                      '1st Met: ${foot.met1ToHeel.toStringAsFixed(1)} mm | 5th Met: ${foot.met5ToHeel.toStringAsFixed(1)} mm',
                  value: foot.metPad,
                  min: 0.0,
                  max: 8.0,
                  unit: 'mm',
                  activeColor: Colors.purpleAccent,
                  onChanged: (val) => setState(() => foot.metPad = val),
                ),
              ],
            ),
          ),
          if (isAnalyzing)
            Container(
              color: Colors.black87,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFF00E5FF)),
                    SizedBox(height: 14),
                    Text('Cloud AI Reading USOL Report & Calculating Alignment...',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sideButton(String side, String label) {
    bool isSelected = selectedSide == side;
    return GestureDetector(
      onTap: () => setState(() => selectedSide = side),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: isSelected ? con
