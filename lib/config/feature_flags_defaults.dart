/// In-app defaults (Firebase Remote Config pattern).
/// UI reads these instantly offline; server + disk can override later.
class FeatureFlagKeys {
  FeatureFlagKeys._();

  static const clientReels = 'client_reels';
  static const clientAiAssistant = 'client_ai_assistant';
  static const clientTrackDriver = 'client_track_driver';
  static const clientChooseDriver = 'client_choose_driver';
  static const clientServiceRequests = 'client_service_requests';
  static const clientSurveys = 'client_surveys';
}

const Map<String, bool> kFeatureFlagDefaults = {
  FeatureFlagKeys.clientReels: true,
  FeatureFlagKeys.clientAiAssistant: true,
  FeatureFlagKeys.clientTrackDriver: true,
  FeatureFlagKeys.clientChooseDriver: false,
  FeatureFlagKeys.clientServiceRequests: true,
  FeatureFlagKeys.clientSurveys: true,
};
