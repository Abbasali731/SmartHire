import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import '../config/app_theme.dart';
import '../config/constants.dart';
import '../services/gemini_service.dart';
import '../services/speech_service.dart';
import '../widgets/question_list_card.dart';
import '../widgets/transcript_card.dart';
import '../widgets/confidence_card.dart';
import '../widgets/correctness_card.dart';
import '../widgets/camera_preview.dart';
import 'package:semantic/confidence_service.dart';

class InterviewScreen extends StatefulWidget {
  final String topic;

  final List<String> questions;

  const InterviewScreen({
    super.key,
    required this.topic,
    required this.questions,
  });

  @override
  State<InterviewScreen> createState() => _InterviewScreenState();
}

class _InterviewScreenState extends State<InterviewScreen> {
  final SpeechService _speechService = SpeechService();
  late GroqService _groqService;
  late ConfidenceService confidenceService;

  int _activeQuestionIndex = 0;
  String _overallTranscript = '';
  String _currentSessionTranscript = '';
  bool _isRecording = false;
  int _correctnessScore = 0;
  String _feedback = '';
  int _confidenceScore = 0;
  bool _isEvaluating = false;
  final TextEditingController _manualAnswerController = TextEditingController();
  final ScrollController _rightPanelController = ScrollController();

  @override
  void initState() {
    super.initState();
    _groqService = GroqService(groqApiKey);

    confidenceService = ConfidenceService("http://127.0.0.1:5000");

    _initSpeech();
  }

  Future<void> _initSpeech() async {
    await _speechService.initialize();
  }

  void _selectQuestion(int index) async {
    setState(() {
      _activeQuestionIndex = index;
    });
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    setState(() {
      _currentSessionTranscript = '[Recording in progress... Speak clearly.]';
      _isRecording = true;
    });
    await _speechService.startListening();
  }

  void _saveCurrentSession() {
    if (_currentSessionTranscript.isNotEmpty &&
        !_currentSessionTranscript.startsWith('[')) {
      if (_overallTranscript.isNotEmpty) {
        _overallTranscript += ' ';
      }
      _overallTranscript += _currentSessionTranscript;
      setState(() {
        _currentSessionTranscript = '';
      });
    }
  }

  Future<void> _stopRecording() async {
    setState(() {
      _isRecording = false;
      _currentSessionTranscript =
          '[Uploading and analyzing audio... Please wait.]';
    });

    final path = await _speechService.stopListening();
    if (path != null && path.isNotEmpty) {
      try {
        final response = await http.get(Uri.parse(path));
        final bytes = response.bodyBytes;

        final transcript = await _groqService.transcribeAudio(bytes);
        if (mounted) {
          setState(() {
            _currentSessionTranscript = transcript;
          });
          _saveCurrentSession();
          await _evaluateAnswer();
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _currentSessionTranscript = '[Transcription Failed: $e]';
          });
        }
      }
    } else {
      if (mounted) {
        setState(() {
          _currentSessionTranscript = '';
        });
      }
    }
  }

  Future<void> _evaluateAnswer() async {
    if (_isEvaluating) return;

    setState(() {
      _isEvaluating = true;
    });

    try {
      final combinedText = [
        _overallTranscript,
        _currentSessionTranscript,
        _manualAnswerController.text,
      ].where((e) => e.trim().isNotEmpty).join(' ');

      if (combinedText.trim().isEmpty) {
        if (!mounted) return;
        setState(() {
          _confidenceScore = 0;
          _correctnessScore = 0;
          _feedback = 'No answer detected';
          _isEvaluating = false;
        });
        return;
      }

      final currentQuestion = widget.questions[_activeQuestionIndex];

      final result = await _groqService.evaluateAnswer(
        currentQuestion,
        combinedText,
      );

      Map<String, dynamic> confidence = {};
      try {
        confidence = await confidenceService.analyze(combinedText);
      } catch (e) {
        print("Confidence API failed: $e");
      }

      double baseScore = (confidence["score"] ?? 0).toDouble();
      final rating = (confidence["rating"] ?? "").toString().toLowerCase();

      if (rating == "excellent") {
        baseScore += 5;
      } else if (rating == "good") {
        baseScore += 2;
      } else if (rating == "poor") {
        baseScore -= 5;
      }

      int finalConfidence = baseScore.clamp(0, 100).round();

      int correctness = result["score"] ?? 0;

      if (correctness < 15) {
        finalConfidence = (finalConfidence * 0.6).round();
      }

      if (!mounted) return;

      setState(() {
        _confidenceScore = finalConfidence;
        _correctnessScore = correctness;
        _feedback = result["feedback"] ?? "No feedback";
        _isEvaluating = false;
      });

      Future.delayed(const Duration(milliseconds: 100), () {
        if (_rightPanelController.hasClients) {
          _rightPanelController.animateTo(
            _rightPanelController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      print("Evaluation failed: $e");

      if (!mounted) return;

      setState(() {
        _isEvaluating = false;
        _feedback = "Something went wrong. Try again.";
      });
    }
  }

  void _retryCurrentQuestion() async {
    if (_isRecording) {
      await _speechService.cancel();
    }
    setState(() {
      _currentSessionTranscript = '';
      _overallTranscript = '';
      _manualAnswerController.clear();
      _isRecording = false;
      _confidenceScore = 0;
      _correctnessScore = 0;
      _feedback = '';
    });
  }

  void _endInterview() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'End Interview?',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Are you sure you want to end the interview?\n\nFinal Score: $_confidenceScore%',
          style: GoogleFonts.inter(color: AppColors.textSecondary, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Continue',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'End Interview',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _speechService.cancel();
    _manualAnswerController.dispose();
    _rightPanelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF0F4F8), Color(0xFFE8EDF2), Color(0xFFF5F7FA)],
          ),
        ),
        child: Column(
          children: [
            _buildAppBar(),

            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth > 900) {
                    return _buildWideLayout();
                  }
                  return _buildNarrowLayout();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.tealAccent],
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.smart_toy_outlined,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Interview Prep AI',
            style: GoogleFonts.inter(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              widget.topic,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
          const Spacer(),
          // Record button
          _buildRecordButton(),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.settings_outlined,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Settings',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordButton() {
    return GestureDetector(
      onTap: _toggleRecording,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: _isRecording
              ? AppColors.danger.withValues(alpha: 0.1)
              : AppColors.success.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _isRecording
                ? AppColors.danger.withValues(alpha: 0.3)
                : AppColors.success.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: [
            Icon(
              _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
              size: 18,
              color: _isRecording ? AppColors.danger : AppColors.success,
            ),
            const SizedBox(width: 8),
            Text(
              _isRecording ? 'Stop Recording' : 'Start Recording',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _isRecording ? AppColors.danger : AppColors.success,
              ),
            ),
            if (_isRecording) ...[
              const SizedBox(width: 8),
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.recording,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWideLayout() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Panel
          SizedBox(
            width: 300,
            child: QuestionListCard(
              questions: widget.questions,
              activeIndex: _activeQuestionIndex,
              onQuestionTap: _selectQuestion,
            ),
          ),

          const SizedBox(width: 20),

          Expanded(
            child: Column(
              children: [
                Expanded(flex: 5, child: _buildRecordingArea()),
                const SizedBox(height: 20),

                Expanded(
                  flex: 5,
                  child: TranscriptCard(
                    transcript:
                        _overallTranscript +
                        (_currentSessionTranscript.isEmpty
                            ? ''
                            : ' ' + _currentSessionTranscript),
                    isRecording: _isRecording,
                  ),
                ),

                const SizedBox(height: 20),

                TextField(
                  controller: _manualAnswerController,
                  maxLines: 4,
                  onChanged: (val) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: "You can also type your answer here...",
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),

                const SizedBox(height: 4),

                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${_manualAnswerController.text.length} characters',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AppColors.textHint,
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isEvaluating ? null : _evaluateAnswer,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isEvaluating
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            "Evaluate Answer",
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 20),

          SizedBox(
            width: 260,
            child: SingleChildScrollView(
              controller: _rightPanelController,
              child: _isEvaluating
                  ? _buildLoadingCard()
                  : (_confidenceScore == 0 &&
                        _correctnessScore == 0 &&
                        _feedback.isEmpty)
                  ? _buildEmptyStateCard()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ConfidenceCard(
                          score: _confidenceScore,
                          onRetry: () {
                            _retryCurrentQuestion();
                            setState(() {
                              _confidenceScore = 0;
                              _correctnessScore = 0;
                              _feedback = "";
                            });
                          },
                          onEnd: _endInterview,
                          isEvaluating: _isEvaluating,
                        ),
                        const SizedBox(height: 16),
                        CorrectnessCard(
                          score: _correctnessScore,
                          feedback: _feedback,
                        ),
                        const SizedBox(height: 16),
                        _buildInsightCard(),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNarrowLayout() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          SizedBox(height: 250, child: _buildRecordingArea()),
          const SizedBox(height: 16),

          SizedBox(
            height: 300,
            child: QuestionListCard(
              questions: widget.questions,
              activeIndex: _activeQuestionIndex,
              onQuestionTap: _selectQuestion,
            ),
          ),

          const SizedBox(height: 16),

          SizedBox(
            height: 300,
            child: TranscriptCard(
              transcript:
                  _overallTranscript +
                  (_currentSessionTranscript.isEmpty
                      ? ''
                      : ' ' + _currentSessionTranscript),
              isRecording: _isRecording,
            ),
          ),

          const SizedBox(height: 16),

          TextField(
            controller: _manualAnswerController,
            maxLines: 4,
            onChanged: (val) => setState(() {}),
            decoration: InputDecoration(
              hintText: "You can also type your answer here...",
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),

          const SizedBox(height: 4),

          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${_manualAnswerController.text.length} characters',
              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint),
            ),
          ),

          const SizedBox(height: 10),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isEvaluating ? null : _evaluateAnswer,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isEvaluating
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      "Evaluate Answer",
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),

          const SizedBox(height: 16),

          _isEvaluating
              ? _buildLoadingCard()
              : (_confidenceScore == 0 &&
                    _correctnessScore == 0 &&
                    _feedback.isEmpty)
              ? _buildEmptyStateCard()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConfidenceCard(
                      score: _confidenceScore,
                      onRetry: _retryCurrentQuestion,
                      onEnd: _endInterview,
                      isEvaluating: _isEvaluating,
                    ),
                    const SizedBox(height: 16),
                    CorrectnessCard(
                      score: _correctnessScore,
                      feedback: _feedback,
                    ),
                    const SizedBox(height: 16),
                    _buildInsightCard(),
                  ],
                ),

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.tealAccent),
          ),
          const SizedBox(height: 20),
          Text(
            "Analyzing your answer...",
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyStateCard() {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.analytics_outlined,
            size: 48,
            color: AppColors.textHint.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 20),
          Text(
            "Your Results Will Appear Here",
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            "Start speaking or type your answer to get AI feedback.",
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildInsightCard() {
    String insight;
    if (_confidenceScore >= 70 && _correctnessScore < 50) {
      insight = "You sound confident, but your answer lacks accuracy.";
    } else if (_confidenceScore < 50 && _correctnessScore >= 70) {
      insight = "Your answer is correct, but delivery lacks confidence.";
    } else if (_confidenceScore >= 70 && _correctnessScore >= 70) {
      insight = "Strong answer with confident delivery.";
    } else {
      insight = "Work on both understanding and communication.";
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lightbulb_outline_rounded,
            color: Colors.orange,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              insight,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordingArea() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Live camera preview
            const CameraPreview(),
            // REC indicator
            if (_isRecording)
              Positioned(
                top: 16,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: AppColors.recording,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'REC',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            // Current question overlay at bottom
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.7),
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Q${_activeQuestionIndex + 1}: ${widget.questions[_activeQuestionIndex]}',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '${_activeQuestionIndex + 1}/${widget.questions.length}',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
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
}
