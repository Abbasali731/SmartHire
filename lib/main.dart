import 'package:flutter/material.dart';
import 'config/app_theme.dart';
import 'screens/topic_screen.dart';

void main() {
  runApp(const InterviewPrepApp());
}

class InterviewPrepApp extends StatelessWidget {
  const InterviewPrepApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Interview Prep AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const TopicScreen(),
    );
  }
}
