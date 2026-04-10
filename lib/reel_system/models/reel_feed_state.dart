import 'reel_restaurant_group.dart';

class ReelFeedState {
  final List<ReelRestaurantGroup> groups;
  final String? nextCursor;
  final bool hasMore;
  final bool isLoading;
  final String sourceLabel;
  final String? infoMessage;

  const ReelFeedState({
    required this.groups,
    required this.nextCursor,
    required this.hasMore,
    required this.isLoading,
    required this.sourceLabel,
    this.infoMessage,
  });
}
