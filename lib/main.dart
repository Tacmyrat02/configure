
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'relay_automator.dart';
import 'gitee_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env");
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState(),
      child: const RelayApp(),
    ),
  );
}

class AppState extends ChangeNotifier {
  final TextEditingController ipController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController linkController = TextEditingController();
  final TextEditingController portController = TextEditingController(text: "8465");
  
  bool _syncToGitee = true;
  bool get syncToGitee => _syncToGitee;

  void setSyncToGitee(bool value) {
    _syncToGitee = value;
    notifyListeners();
  }
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String _logs = "";
  String get logs => _logs;

  String _resultLink = "";
  String get resultLink => _resultLink;

  String _v2rayLink = "";
  String get v2rayLink => _v2rayLink;

  void addLog(String message) {
    _logs += "$message\n";
    notifyListeners();
  }

  void clearLogs() {
    _logs = "";
    _resultLink = "";
    _v2rayLink = "";
    notifyListeners();
  }

  Future<void> startConfig() async {
    if (ipController.text.isEmpty || passwordController.text.isEmpty || linkController.text.isEmpty) {
      addLog("❌ Please fill all fields");
      return;
    }

    _isLoading = true;
    _resultLink = "";
    _logs = "";
    notifyListeners();

    RelayAutomator? automator;
    try {
      automator = RelayAutomator(
        host: ipController.text.trim(),
        password: passwordController.text.trim(),
        onLog: addLog,
      );

      await automator.connect();
      await automator.initialVpsSetup();
      
      final fixedVlessUuid = dotenv.env['FIXED_VLESS_UUID'] ?? "a95ca2b3-0044-4fa1-8fcf-d0bac7287706";
      const vlessPort = 8443;
      await automator.setupV2RayServer(fixedVlessUuid, vlessPort);
      _v2rayLink = automator.generateDirectV2RayLink(ipController.text.trim(), vlessPort, fixedVlessUuid);
      
      final config = automator.decodeLink(linkController.text.trim());
      await automator.installGost();
      
      final relayPort = int.tryParse(portController.text) ?? 8465;
      await automator.setupGostRelay(config['host'], config['port'], relayPort);
      
      _resultLink = automator.generateOutputLink(ipController.text.trim(), relayPort, config);
      addLog("\n✅ ALL DONE! Both Relay and Direct links generated.");

      if (_syncToGitee) {
        addLog("☁️ Syncing to Gitee...");
        final gitee = GiteeService();
        final success = await gitee.updateFile("$_resultLink\n\n$_v2rayLink");
        if (success) {
          addLog("✅ Gitee updated successfully!");
        } else {
          addLog("⚠️ Gitee update failed. Check your token/repo.");
        }
      }
      
    } catch (e) {
      addLog("\n❌ ERROR: $e");
    } finally {
      _isLoading = false;
      automator?.disconnect();
      notifyListeners();
    }
  }
}

class RelayApp extends StatelessWidget {
  const RelayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Relay Configurator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blueAccent,
          brightness: Brightness.dark,
          primary: Colors.blueAccent,
          secondary: Colors.cyanAccent,
        ),
        textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme),
      ),
      home: const ConfigurationPage(),
    );
  }
}

class ConfigurationPage extends StatelessWidget {
  const ConfigurationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = Provider.of<AppState>(context);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 32),
                _buildInputSection(context, state),
                const SizedBox(height: 32),
                if (state.isLoading || state.logs.isNotEmpty) _buildLogSection(state),
                if (state.resultLink.isNotEmpty || state.v2rayLink.isNotEmpty) _buildResultSection(context, state),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(FontAwesomeIcons.server, color: Colors.blueAccent, size: 28),
            const SizedBox(width: 12),
            Text(
              'Relay Configurator',
              style: GoogleFonts.outfit(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                letterSpacing: -1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Automate your VPS relay setup in seconds',
          style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 16),
        ),
      ],
    );
  }

  Widget _buildInputSection(BuildContext context, AppState state) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          _buildTextField(
            controller: state.ipController,
            label: 'VPS IP Address',
            icon: Icons.public,
            hint: 'e.g. 85.193.83.142',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: state.passwordController,
            label: 'Root Password',
            icon: Icons.lock,
            hint: '••••••••',
            isPassword: true,
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: state.linkController,
            label: 'SS / VLESS Link',
            icon: Icons.link,
            hint: 'ss://... or vless://...',
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: state.portController,
            label: 'Relay Port',
            icon: Icons.settings_input_component,
            hint: '8465',
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 24),
          _buildSyncToggle(state),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: state.isLoading ? null : () => state.startConfig(),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blueAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: state.isLoading
                  ? const SpinKitThreeBounce(color: Colors.white, size: 24)
                  : const Text('Start Configuration', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncToggle(AppState state) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.02),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          const Icon(FontAwesomeIcons.github, size: 20, color: Colors.greenAccent),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sync to Gitee', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                Text('Automatically update ene.txt', style: TextStyle(fontSize: 11, color: Colors.white54)),
              ],
            ),
          ),
          Switch(
            value: state.syncToGitee,
            onChanged: (val) => state.setSyncToGitee(val),
            activeColor: Colors.greenAccent,
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hint,
    bool isPassword = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.blueAccent)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: isPassword,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 16),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
            prefixIcon: Icon(icon, color: Colors.white.withOpacity(0.5), size: 18),
            filled: true,
            fillColor: Colors.black.withOpacity(0.2),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
        ),
      ],
    );
  }

  Widget _buildLogSection(AppState state) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.4),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.terminal, color: Colors.greenAccent, size: 18),
              SizedBox(width: 8),
              Text('Live Logs', style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            state.logs.isEmpty ? "Initializing..." : state.logs,
            style: GoogleFonts.firaCode(fontSize: 12, color: Colors.white.withOpacity(0.8)),
          ),
        ],
      ),
    );
  }

  Widget _buildResultSection(BuildContext context, AppState state) {
    return Column(
      children: [
        if (state.resultLink.isNotEmpty && state.v2rayLink.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: SizedBox(
              width: double.infinity,
              height: 64,
              child: ElevatedButton.icon(
                onPressed: () {
                  final combined = "RELAY LINK:\n${state.resultLink}\n\nDIRECT V2RAY LINK:\n${state.v2rayLink}";
                  Clipboard.setData(ClipboardData(text: combined));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Both links copied to clipboard!')),
                  );
                },
                icon: const Icon(Icons.copy_all, size: 24),
                label: const Text('COPY ALL LINKS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.greenAccent.withOpacity(0.2),
                  foregroundColor: Colors.greenAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Colors.greenAccent, width: 2),
                  ),
                ),
              ),
            ),
          ),
        if (state.resultLink.isNotEmpty)
          _buildLinkCard(
            context,
            title: '🔗 RELAY LINK (Optimized)',
            subtitle: 'Uses your VPS to tunnel traffic to the blocked host.',
            link: state.resultLink,
            color: Colors.cyanAccent,
          ),
        if (state.v2rayLink.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _buildLinkCard(
              context,
              title: '💻 DIRECT V2RAY LINK (On VPS)',
              subtitle: 'Direct VLESS connection to your VPS with BBR optimization.',
              link: state.v2rayLink,
              color: Colors.blueAccent,
            ),
          ),
        const SizedBox(height: 24),
        Center(
          child: TextButton.icon(
            onPressed: () => state.clearLogs(),
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Start Over'),
            style: TextButton.styleFrom(foregroundColor: Colors.white54),
          ),
        ),
      ],
    );
  }

  Widget _buildLinkCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String link,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.5)),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              link,
              style: GoogleFonts.firaCode(fontSize: 13),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: link));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Copied to clipboard')),
                );
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copy Link'),
              style: ElevatedButton.styleFrom(
                backgroundColor: color.withOpacity(0.2),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
