import 'meal_reel.dart';

class ReelRestaurantGroup {
  final int restaurantId;
  final String restaurantName;
  final String restaurantLogo;
  final String distanceLabel;
  final List<MealReel> meals;

  const ReelRestaurantGroup({
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantLogo,
    required this.distanceLabel,
    required this.meals,
  });

  ReelRestaurantGroup copyWith({List<MealReel>? meals}) {
    return ReelRestaurantGroup(
      restaurantId: restaurantId,
      restaurantName: restaurantName,
      restaurantLogo: restaurantLogo,
      distanceLabel: distanceLabel,
      meals: meals ?? this.meals,
    );
  }
}
