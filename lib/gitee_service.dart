
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class GiteeService {
  String get baseUrl => dotenv.env['GITEE_BASE_URL'] ?? 'gitee.com';
  String get owner => dotenv.env['GITEE_OWNER'] ?? '';
  String get repo => dotenv.env['GITEE_REPO'] ?? '';
  String get accessToken => dotenv.env['GITEE_TOKEN'] ?? '';
  String get path => dotenv.env['GITEE_PATH'] ?? '';

  Future<String?> _getFileSha() async {
    if (owner.isEmpty || repo.isEmpty || accessToken.isEmpty) return null;
    try {
      final response = await http.get(
        Uri.parse('https://$baseUrl/api/v5/repos/$owner/$repo/contents/$path?access_token=$accessToken'),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['sha'];
      }
    } catch (_) {}
    return null;
  }

  Future<bool> updateFile(String content) async {
    final sha = await _getFileSha();
    if (sha == null) return false;

    final encodedContent = base64Encode(utf8.encode(content));
    final body = {
      'content': encodedContent,
      'message': 'Auto-updated by Relay Configurator',
      'sha': sha,
      'branch': 'main',
    };

    try {
      final response = await http.put(
        Uri.parse('https://$baseUrl/api/v5/repos/$owner/$repo/contents/$path?access_token=$accessToken'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }
}
