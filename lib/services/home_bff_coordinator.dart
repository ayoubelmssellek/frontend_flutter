/// Gates home side-fetches while GET /home BFF is the source of truth.
///
/// Without this, LocationAppBar / RatingSection / ClientHomeStateNotifier /
/// BusinessTypesSection each fire their own APIs in parallel with /home.
class HomeBffCoordinator {
  HomeBffCoordinator._();

  /// True from app home mount until prime finishes (success or fallback).
  static bool deferSideFetches = false;

  static void beginPrime() {
    deferSideFetches = true;
    // Also block SWR background re-fetch of types/banners during prime.
  }

  static void endPrime() {
    deferSideFetches = false;
  }
}
