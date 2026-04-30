import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../config/constants.dart';

class GroqService {
  static const String _baseUrl =
      'https://api.groq.com/openai/v1/chat/completions';
  static const String _model = 'llama-3.3-70b-versatile';
  final String _apiKey;

  GroqService(this._apiKey);

  Future<List<String>> generateQuestions(String topic) async {
    final prompt =
        '''
You are an expert interviewer. Generate exactly 12 interview questions for the topic: "$topic".

Rules:
- Questions should range from basic to advanced
- Each question should be clear and concise
- Return ONLY the questions
- Number them properly
''';

    try {
      final response = await _callApi(prompt);

      final lines = response
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .map((line) => line.replaceFirst(RegExp(r'^\d+[\.\)]\s*'), ''))
          .where((line) => line.length > 5)
          .toList();

      return lines;
    } catch (e) {
      throw Exception('Failed to generate questions: $e');
    }
  }

  Future<String> transcribeAudio(Uint8List audioBytes) async {
    final uri = Uri.parse(
      'https://api.groq.com/openai/v1/audio/transcriptions',
    );

    var request = http.MultipartRequest('POST', uri);
    request.headers['Authorization'] = 'Bearer $_apiKey';

    request.fields['model'] = 'whisper-large-v3';
    request.fields['language'] = 'en';

    request.files.add(
      http.MultipartFile.fromBytes('file', audioBytes, filename: 'audio.webm'),
    );

    try {
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['text'] ?? '';
      } else {
        throw Exception('Transcription failed');
      }
    } catch (e) {
      throw Exception('Transcription error: $e');
    }
  }

  Future<Map<String, dynamic>> evaluateAnswer(
    String question,
    String answer,
  ) async {
    // Basic validation
    if (answer.trim().length < 5) {
      return {"score": 0, "feedback": "Answer too short."};
    }

    final prompt =
        """
You are a strict technical interviewer.

Question:
"$question"

Candidate Answer:
"$answer"

Evaluation Rules:
1. FIRST check relevance:
   - If answer is NOT related to the question → score MUST be 0–10
2. If partially relevant → 20–50
3. If correct but incomplete → 50–70
4. If correct, clear, and complete → 70–100

IMPORTANT:
- DO NOT give marks for grammar, fluency, or confidence
- ONLY evaluate technical relevance and correctness
- Be strict like a real interviewer

Return ONLY valid JSON:

{
  "score": number,
  "feedback": "short explanation"
}
""";

    try {
      final response = await _callApi(prompt);

      final cleaned = response
          .replaceAll('```json', '')
          .replaceAll('```', '')
          .trim();

      final data = jsonDecode(cleaned);

      int score = (data["score"] ?? 0);
      String feedback = data["feedback"] ?? "";

      return {
        "score": score.clamp(0, 100),
        "feedback": feedback.isNotEmpty ? feedback : "Needs improvement.",
      };
    } catch (e) {
      return {"score": 0, "feedback": "Evaluation failed. Try again."};
    }
  }

  Future<String> _callApi(String prompt) async {
    final response = await http.post(
      Uri.parse(_baseUrl),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $_apiKey',
      },
      body: jsonEncode({
        'model': _model,
        'messages': [
          {'role': 'user', 'content': prompt},
        ],
        'temperature': 0.3,
        'max_tokens': 512,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['choices'][0]['message']['content'];
    } else {
      throw Exception('Groq API Error: ${response.body}');
    }
  }
}
