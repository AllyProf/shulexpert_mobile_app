import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../math_toolkit/presentation/math_common.dart';

class QuizQuestion {
  final String question;
  final String answer;
  final List<String> options;
  final String explanation;

  const QuizQuestion({
    required this.question,
    required this.answer,
    required this.options,
    this.explanation = '',
  });

  factory QuizQuestion.from({
    required String question,
    required String answer,
    required Iterable<String> candidates,
    String explanation = '',
    math.Random? random,
  }) {
    final r = random ?? math.Random();
    final others = candidates.where((c) => c != answer).toSet().toList()
      ..shuffle(r);
    final options = [answer, ...others.take(3)]..shuffle(r);
    return QuizQuestion(
      question: question,
      answer: answer,
      options: options,
      explanation: explanation,
    );
  }
}

class ExplorerQuiz extends StatefulWidget {
  final QuizQuestion Function() generate;
  const ExplorerQuiz({super.key, required this.generate});

  @override
  State<ExplorerQuiz> createState() => _ExplorerQuizState();
}

class _ExplorerQuizState extends State<ExplorerQuiz> {
  QuizQuestion? _question;
  String? _chosen;
  int _score = 0;
  int _answered = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _question;
    return MathCard(
      title: mt(context, 'Jaribu maarifa yako', 'Test your knowledge'),
      trailing: _answered == 0
          ? null
          : Text(
              '$_score/$_answered',
              style: mathText(context, size: 12, color: p.muted),
            ),
      children: [
        if (q == null)
          OutlinedButton.icon(
            onPressed: () => setState(() => _question = widget.generate()),
            icon: const Icon(Icons.quiz_outlined, size: 18),
            label: Text(mt(context, 'Anza maswali', 'Start quiz')),
          )
        else ...[
          Text(
            q.question,
            style: mathText(context, size: 14, weight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          for (final option in q.options)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _chosen != null
                    ? null
                    : () => setState(() {
                        _chosen = option;
                        _answered++;
                        if (option == q.answer) _score++;
                      }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: _chosen == null
                        ? p.chip
                        : option == q.answer
                        ? const Color(0xFF2E7D32).withValues(alpha: .16)
                        : option == _chosen
                        ? const Color(0xFFC62828).withValues(alpha: .14)
                        : p.chip,
                    border: Border.all(
                      color: _chosen != null && option == q.answer
                          ? const Color(0xFF2E7D32)
                          : _chosen == option
                          ? const Color(0xFFC62828)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          option,
                          style: mathText(
                            context,
                            size: 13,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (_chosen != null && option == q.answer)
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: Color(0xFF2E7D32),
                        ),
                      if (_chosen == option && option != q.answer)
                        const Icon(
                          Icons.cancel_rounded,
                          size: 18,
                          color: Color(0xFFC62828),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (_chosen != null) ...[
            if (q.explanation.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  q.explanation,
                  style: mathText(
                    context,
                    size: 12,
                    weight: FontWeight.w500,
                    color: p.muted,
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() {
                  _question = widget.generate();
                  _chosen = null;
                }),
                child: Text(mt(context, 'Swali linalofuata', 'Next question')),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
