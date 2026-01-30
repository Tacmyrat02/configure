
import 'dart:convert';
import 'package:dartssh2/dartssh2.dart';
import 'dart:async';

class RelayAutomator {
  final String host;
  final String username;
  final String password;
  final Function(String) onLog;

  RelayAutomator({
    required this.host,
    this.username = 'root',
    required this.password,
    required this.onLog,
  });

  SSHClient? _client;

  Future<void> connect() async {
    onLog("🔗 Connecting to $host as $username...");
    try {
      final socket = await SSHSocket.connect(host, 22);
      _client = SSHClient(
        socket,
        username: username,
        onPasswordRequest: () => password,
      );
      // Wait for session to be established
      await _client!.authenticated;
      onLog("✅ SSH connection established");
    } catch (e) {
      throw Exception("SSH connection failed: $e");
    }
  }

  Future<String> runCommand(String command) async {
    if (_client == null) throw Exception("Not connected");
    onLog("   Executing: ${command.length > 50 ? command.substring(0, 50) + '...' : command}");
    
    final session = await _client!.execute(command);
    final stdout = StringBuffer();
    final stderr = StringBuffer();

    // Listen to stdout and stderr simultaneously
    final stdoutFuture = session.stdout.listen((data) => stdout.write(utf8.decode(data))).asFuture();
    final stderrFuture = session.stderr.listen((data) => stderr.write(utf8.decode(data))).asFuture();

    await Future.wait([stdoutFuture, stderrFuture]);
    final exitCode = await session.exitCode;

    if (exitCode != 0) {
      final errorMsg = stderr.toString().trim();
      onLog("   ⚠️ Command failed (exit $exitCode): $errorMsg");
      // Some commands might report errors but still "succeed" for our purposes (like mkdir -p if it exists)
      // but we return the output anyway.
    }
    
    return stdout.toString().trim();
  }

  Future<void> initialVpsSetup() async {
    onLog("🛠️ Optimizing VPS and Enabling BBR Speed Boost...");
    final commands = [
      'sudo apt update && sudo apt upgrade -y',
      'sudo apt install curl wget nano git python3 nginx -y',
      'sudo bash -c "echo \'net.core.default_qdisc=fq\' >> /etc/sysctl.conf"',
      'sudo bash -c "echo \'net.ipv4.tcp_congestion_control=bbr\' >> /etc/sysctl.conf"',
      'sudo bash -c "echo \'net.ipv4.tcp_fastopen=3\' >> /etc/sysctl.conf"',
      'sudo sysctl -p'
    ];

    for (var cmd in commands) {
      await runCommand(cmd);
    }

    final bbrStatus = await runCommand('sysctl net.ipv4.tcp_congestion_control');
    onLog("🚀 BBR Status: $bbrStatus");
  }

  Future<void> setupV2RayServer(String vlessUuid, int vlessPort) async {
    onLog("💻 Setting up V2Ray/Xray ($vlessPort)...");
    final configJson = {
      "inbounds": [{
        "port": vlessPort,
        "protocol": "vless",
        "settings": {"clients": [{"id": vlessUuid}], "decryption": "none"},
        "streamSettings": {"network": "tcp", "tcpSettings": {"header": {"type": "http"}}}
      }],
      "outbounds": [{"protocol": "freedom", "settings": {"domainStrategy": "UseIP"}}]
    };
    final jsonString = jsonEncode(configJson);

    final cmds = [
      'sudo mkdir -p /usr/local/etc/v2ray',
      'echo \'$jsonString\' | sudo tee /usr/local/etc/v2ray/config.json > /dev/null',
      'bash <(curl -L https://raw.githubusercontent.com/v2fly/fhs-install-v2ray/master/install-release.sh)',
      'sudo systemctl enable v2ray && sudo systemctl restart v2ray'
    ];

    for (var cmd in cmds) {
      await runCommand(cmd);
    }
  }

  Future<void> installGost() async {
    onLog("📦 Installing Gost Relay Tool...");
    final cmds = [
      'wget -q https://github.com/ginuerzh/gost/releases/download/v2.11.5/gost-linux-amd64-2.11.5.gz',
      'gzip -d gost-linux-amd64-2.11.5.gz || true',
      'chmod +x gost-linux-amd64-2.11.5',
      'sudo mv gost-linux-amd64-2.11.5 /usr/local/bin/gost'
    ];
    for (var cmd in cmds) {
      await runCommand(cmd);
    }
  }

  Future<void> setupGostRelay(String blockedHost, int blockedPort, int relayPort) async {
    onLog("⚙️ Setting up GOST Tunnel to $blockedHost:$blockedPort...");
    final serviceName = "gost-relay-$relayPort";
    final serviceConfig = """[Unit]
Description=Gost Relay
After=network.target
[Service]
ExecStart=/usr/local/bin/gost -L=tcp://:$relayPort/$blockedHost:$blockedPort -L=udp://:$relayPort/$blockedHost:$blockedPort
Restart=always
User=nobody
[Install]
WantedBy=multi-user.target""";

    final cmds = [
      'echo "$serviceConfig" | sudo tee /etc/systemd/system/$serviceName.service > /dev/null',
      'sudo systemctl daemon-reload',
      'sudo systemctl enable $serviceName && sudo systemctl restart $serviceName'
    ];

    for (var cmd in cmds) {
      await runCommand(cmd);
    }
  }

  String _safeDecode(String input) {
    try {
      return Uri.decodeComponent(input);
    } catch (_) {
      return input;
    }
  }

  Map<String, dynamic> decodeLink(String link) {
    try {
      if (link.startsWith('vless://')) {
        final mainPart = link.substring(8).split('#');
        final fragment = mainPart.length > 1 ? _safeDecode(mainPart[1]) : "Relay";
        final userHostParams = mainPart[0].split('?');
        final userHost = userHostParams[0];
        final userInfoHost = userHost.split('@');
        final uuid = userInfoHost[0];
        final hostPort = userInfoHost[1].split(':');
        final host = hostPort[0];
        final port = int.parse(hostPort[1]);

        return {
          'uuid': uuid,
          'host': host,
          'port': port,
          'type': 'vless',
          'fragment': fragment,
        };
      } else if (link.startsWith('ss://')) {
        final mainPart = link.substring(5).split('#');
        final fragment = mainPart.length > 1 ? _safeDecode(mainPart[1]) : "Relay";
        final userInfoHost = mainPart[0].split('@');

        String? method;
        String? password;
        String? host;
        int? port;

        if (userInfoHost.length == 2) {
          final userInfo = userInfoHost[0];
          final decoded = utf8.decode(base64Decode(userInfo + ('=' * ((4 - userInfo.length % 4) % 4))));
          final split = decoded.split(':');
          method = split[0];
          password = split[1] == "" ? "" : split.sublist(1).join(':'); // Handle passwords containing ':'
          final hostPort = userInfoHost[1].split(':');
          host = hostPort[0];
          port = int.parse(hostPort[1]);
        } else {
          // Alternative format: ss://BASE64(method:pass@host:port)
          final decoded = utf8.decode(base64Decode(userInfoHost[0] + ('=' * ((4 - userInfoHost[0].length % 4) % 4))));
          final atSplit = decoded.split('@');
          final userPart = atSplit[0].split(':');
          method = userPart[0];
          password = userPart[1];
          final hostPort = atSplit[1].split(':');
          host = hostPort[0];
          port = int.parse(hostPort[1]);
        }

        return {
          'method': method,
          'password': password,
          'host': host,
          'port': port,
          'type': 'shadowsocks',
          'fragment': fragment
        };
      }
    } catch (e) {
      throw Exception("Failed to parse link: $e. Please check the format.");
    }
    throw Exception("Unsupported link format");
  }

  String generateOutputLink(String relayIp, int relayPort, Map<String, dynamic> config) {
    if (config['type'] == 'vless') {
      return "vless://${config['uuid']}@$relayIp:$relayPort?type=tcp&headerType=http#${config['fragment']}_Relay";
    } else {
      final methodPass = base64Encode(utf8.encode("${config['method']}:${config['password']}")).replaceAll('=', '');
      return "ss://$methodPass@$relayIp:$relayPort#${config['fragment']}📱🍎";
    }
  }

  String generateDirectV2RayLink(String ip, int port, String uuid) {
    return "vless://$uuid@$ip:$port?type=tcp&headerType=http#Russia🔋";
  }

  void disconnect() {
    _client?.close();
  }
}
