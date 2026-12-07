import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/models/survey_model.dart';
import 'package:food_app/providers/survey_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/system_inset.dart';

String _tr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

/// Full-width survey bar above the bottom nav — light card, close + tap to answer.
class SurveyHomeCard extends ConsumerWidget {
  const SurveyHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    context.locale;
    final async = ref.watch(activeSurveyProvider);

    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (survey) {
        if (survey == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Material(
            color: Colors.transparent,
            elevation: 0,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => openSurveySheet(context, ref, survey),
              child: Ink(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.hairlineSoft),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.ink.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          color: AppColors.primary,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              survey.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              (survey.description ?? '').trim().isNotEmpty
                                  ? survey.description!.trim()
                                  : _tr(
                                      'surveys.tap_to_answer',
                                      'Tap to answer',
                                    ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.muted,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: _tr('surveys.not_now', 'Not now'),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        onPressed: () => _dismissSurvey(context, ref, survey),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.muted,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

void _clearSurveyBar(WidgetRef ref) {
  ref.invalidate(activeSurveyProvider);
}

Future<void> _dismissSurvey(
  BuildContext context,
  WidgetRef ref,
  Survey survey,
) async {
  final result = await ref.read(surveyRepositoryProvider).respond(
        surveyId: survey.id,
        status: 'dismissed',
      );
  if (!context.mounted) return;
  if (result['success'] == true || result['gone'] == true) {
    if (result['gone'] == true) {
      MessageHandler.showMessage(context, 'surveys.no_longer_available');
    }
    _clearSurveyBar(ref);
    return;
  }
  MessageHandler.showMessage(
    context,
    result['error_key']?.toString() ?? 'error.unknown',
  );
}

Future<void> openSurveySheet(
  BuildContext context,
  WidgetRef ref,
  Survey survey,
) async {
  // Survey may have been deleted in the dashboard since Home last loaded it.
  final fresh = await ref.read(surveyRepositoryProvider).fetchActive();
  if (!context.mounted) return;
  final next = fresh['survey'];
  if (fresh['success'] != true ||
      next is! Survey ||
      next.id != survey.id ||
      next.questions.isEmpty) {
    MessageHandler.showMessage(context, 'surveys.no_longer_available');
    _clearSurveyBar(ref);
    return;
  }

  final answered = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SurveyAnswerSheet(survey: next),
  );
  if (answered == true) {
    _clearSurveyBar(ref);
  }
}

class _SurveyAnswerSheet extends ConsumerStatefulWidget {
  const _SurveyAnswerSheet({required this.survey});

  final Survey survey;

  @override
  ConsumerState<_SurveyAnswerSheet> createState() => _SurveyAnswerSheetState();
}

class _SurveyAnswerSheetState extends ConsumerState<_SurveyAnswerSheet> {
  final Map<int, TextEditingController> _textCtrls = {};
  final Map<int, String?> _single = {};
  final Map<int, Set<String>> _multi = {};
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final q in widget.survey.questions) {
      if (q.type == 'text') {
        _textCtrls[q.id] = TextEditingController();
      } else if (q.type == 'multi_choice') {
        _multi[q.id] = <String>{};
      }
    }
  }

  @override
  void dispose() {
    for (final c in _textCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic>? _collectAnswers() {
    final answers = <String, dynamic>{};
    for (final q in widget.survey.questions) {
      final key = q.id.toString();
      if (q.type == 'text') {
        final text = _textCtrls[q.id]?.text.trim() ?? '';
        if (q.required && text.isEmpty) {
          setState(
            () => _error = _tr(
              'surveys.required',
              'Please answer all required questions',
            ),
          );
          return null;
        }
        answers[key] = text;
      } else if (q.type == 'single_choice') {
        final choice = _single[q.id]?.trim() ?? '';
        if (q.required && choice.isEmpty) {
          setState(
            () => _error = _tr(
              'surveys.required',
              'Please answer all required questions',
            ),
          );
          return null;
        }
        answers[key] = choice;
      } else if (q.type == 'multi_choice') {
        final list = (_multi[q.id] ?? <String>{}).toList();
        if (q.required && list.isEmpty) {
          setState(
            () => _error = _tr(
              'surveys.required',
              'Please answer all required questions',
            ),
          );
          return null;
        }
        answers[key] = list;
      }
    }
    return answers;
  }

  Future<void> _submit() async {
    final answers = _collectAnswers();
    if (answers == null) return;
    await _respond(status: 'completed', answers: answers);
  }

  Future<void> _dismiss() async {
    await _respond(status: 'dismissed');
  }

  Future<void> _respond({
    required String status,
    Map<String, dynamic>? answers,
  }) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final result = await ref.read(surveyRepositoryProvider).respond(
          surveyId: widget.survey.id,
          status: status,
          answers: answers,
        );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (result['success'] == true || result['gone'] == true) {
      if (result['gone'] == true) {
        MessageHandler.showMessage(context, 'surveys.no_longer_available');
      }
      Navigator.of(context).pop(true);
      return;
    }
    MessageHandler.showMessage(
      context,
      result['error_key']?.toString() ?? 'error.unknown',
    );
  }

  @override
  Widget build(BuildContext context) {
    context.locale;
    final bottom = sheetBottomInset(context);
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.hairline,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.survey.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _submitting ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            if ((widget.survey.description ?? '').trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.survey.description!.trim(),
                    style: const TextStyle(
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                itemCount: widget.survey.questions.length,
                separatorBuilder: (_, __) => const SizedBox(height: 16),
                itemBuilder: (context, index) {
                  final q = widget.survey.questions[index];
                  return _buildQuestion(q);
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _submitting ? null : _dismiss,
                        child: Text(_tr('surveys.not_now', 'Not now')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.onPrimary,
                                ),
                              )
                            : Text(_tr('surveys.submit', 'Submit')),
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

  Widget _buildQuestion(SurveyQuestion q) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          q.required ? '${q.prompt} *' : q.prompt,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        if (q.type == 'text')
          TextField(
            controller: _textCtrls[q.id],
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: _tr('surveys.type_answer', 'Type your answer'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          )
        else if (q.type == 'single_choice')
          ...q.options.map((opt) {
            final selected = _single[q.id] == opt;
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: selected ? AppColors.primary : AppColors.muted,
              ),
              title: Text(opt),
              onTap: () => setState(() => _single[q.id] = opt),
            );
          })
        else if (q.type == 'multi_choice')
          ...q.options.map(
            (opt) {
              final selected = _multi[q.id] ?? <String>{};
              return CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
                title: Text(opt),
                value: selected.contains(opt),
                onChanged: (v) {
                  setState(() {
                    final next = {...selected};
                    if (v == true) {
                      next.add(opt);
                    } else {
                      next.remove(opt);
                    }
                    _multi[q.id] = next;
                  });
                },
              );
            },
          ),
      ],
    );
  }
}
