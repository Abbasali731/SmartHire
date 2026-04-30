import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../config/app_theme.dart';

class CorrectnessCard extends StatelessWidget {
  final int score;
  final String feedback;

  const CorrectnessCard({
    super.key,
    required this.score,
    required this.feedback,
  });

  String get _message {
    if (score >= 80) return 'Excellent answer';
    if (score >= 60) return 'Good understanding';
    if (score >= 40) return 'Needs improvement';
    if (score > 0) return 'Try to be more accurate';
    return 'Start answering to see feedback';
  }

  Color get _scoreColor {
    if (score >= 80) return AppColors.tealAccent;
    if (score >= 60) return AppColors.primaryLight;
    if (score >= 40) return Colors.orange;
    return AppColors.danger;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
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
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _scoreColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.check_circle_outline,
                  color: _scoreColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Correctness Score',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Score Text
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: 0, end: score),
            duration: const Duration(milliseconds: 800),
            builder: (context, value, _) {
              return Text(
                '$value%',
                style: GoogleFonts.inter(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  color: _scoreColor,
                ),
              );
            },
          ),

          const SizedBox(height: 8),

          Text(
            _message,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),

          const SizedBox(height: 20),
          Text(
            'Feedback',
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
            ),
            width: double.infinity,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Text(
                score == 0 && feedback.isEmpty
                    ? "No answer evaluated yet. Start speaking or typing to see results."
                    : (feedback.isNotEmpty ? feedback : "No feedback available yet."),
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
                softWrap: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
