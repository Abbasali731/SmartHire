import 'dart:convert';
import 'package:http/http.dart' as http;

class ConfidenceService {
  final String baseUrl;

  ConfidenceService(this.baseUrl);

  Future<Map<String, dynamic>> analyze(String text) async {
    final response = await http.post(
      Uri.parse('$baseUrl/analyze-confidence'),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({"text": text}),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception("Confidence API failed");
    }
  }
}