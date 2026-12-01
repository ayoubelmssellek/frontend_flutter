class SurveyQuestion {
  const SurveyQuestion({
    required this.id,
    required this.prompt,
    required this.type,
    required this.options,
    required this.required,
    required this.sortOrder,
  });

  final int id;
  final String prompt;
  final String type; // text | single_choice | multi_choice
  final List<String> options;
  final bool required;
  final int sortOrder;

  factory SurveyQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final options = <String>[];
    if (rawOptions is List) {
      for (final o in rawOptions) {
        final s = o?.toString().trim() ?? '';
        if (s.isNotEmpty) options.add(s);
      }
    }
    return SurveyQuestion(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      prompt: json['prompt']?.toString() ?? '',
      type: json['type']?.toString() ?? 'text',
      options: options,
      required: json['required'] == true ||
          json['required'] == 1 ||
          json['required']?.toString() == '1',
      sortOrder: int.tryParse(json['sort_order']?.toString() ?? '0') ?? 0,
    );
  }
}

class Survey {
  const Survey({
    required this.id,
    required this.title,
    this.description,
    required this.audience,
    required this.questions,
  });

  final int id;
  final String title;
  final String? description;
  final String audience;
  final List<SurveyQuestion> questions;

  factory Survey.fromJson(Map<String, dynamic> json) {
    final rawQs = json['questions'];
    final questions = <SurveyQuestion>[];
    if (rawQs is List) {
      for (final row in rawQs) {
        if (row is Map) {
          questions.add(SurveyQuestion.fromJson(Map<String, dynamic>.from(row)));
        }
      }
    }
    questions.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return Survey(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString(),
      audience: json['audience']?.toString() ?? 'client',
      questions: questions,
    );
  }
}
