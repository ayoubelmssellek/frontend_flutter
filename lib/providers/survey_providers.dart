import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/config/feature_flags_defaults.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/models/survey_model.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/repositories/survey_repository.dart';
import 'package:food_app/services/feature_flags_service.dart';

final surveyRepositoryProvider = Provider<SurveyRepository>(
  (ref) => SurveyRepository(),
);

/// Active survey for the logged-in client, or null.
final activeSurveyProvider = FutureProvider<Survey?>((ref) async {
  var loggedIn = ref.watch(authStateProvider);
  // Home can mount before appStart flips authState — same recovery as ClientHome.
  if (!loggedIn) {
    loggedIn = await SecureStorage.isLoggedIn();
    if (!loggedIn) return null;
  }
  if (!FeatureFlagsService.instance.isOn(FeatureFlagKeys.clientSurveys)) {
    return null;
  }

  final result = await ref.read(surveyRepositoryProvider).fetchActive();
  if (result['success'] != true) return null;
  final survey = result['survey'];
  if (survey is Survey && survey.id > 0 && survey.questions.isNotEmpty) {
    return survey;
  }
  return null;
});
