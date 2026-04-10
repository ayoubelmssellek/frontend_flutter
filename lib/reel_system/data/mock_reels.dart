import '../models/meal_reel.dart';
import '../models/reel_restaurant_group.dart';

const _videoA =
    'https://player.vimeo.com/external/434045526.sd.mp4?s=5c6d20d0c1d4ad6b8ed615dbd7b4c2d7ac713f8f&profile_id=165&oauth2_token_id=57447761';
const _videoB =
    'https://player.vimeo.com/external/371433846.sd.mp4?s=236d31779042f2f20c4afb77540182c212343ec6&profile_id=139&oauth2_token_id=57447761';
const _videoC =
    'https://player.vimeo.com/external/403802536.sd.mp4?s=41a7fbff0ca8223790fb70d137e75ebf70f9137f&profile_id=139&oauth2_token_id=57447761';
const _videoD =
    'https://player.vimeo.com/external/517815116.sd.mp4?s=9f9a8f8210ddcf9ee5539040f7f8b5f3f7c04244&profile_id=139&oauth2_token_id=57447761';
const _thumb =
    'https://images.pexels.com/photos/1640777/pexels-photo-1640777.jpeg?auto=compress&cs=tinysrgb&w=1080';

final List<ReelRestaurantGroup> mockRestaurantReels = [
  ReelRestaurantGroup(
    restaurantId: 11,
    restaurantName: 'Nawa Grill',
    restaurantLogo:
        'https://images.unsplash.com/photo-1556740749-887f6717d7e4?w=200',
    distanceLabel: '1.2 km',
    meals: const [
      MealReel(
        id: 1,
        videoUrl: _videoA,
        hlsUrl: null,
        thumbnailUrl: _thumb,
        previewGifUrl: null,
        duration: 12,
        restaurantId: 11,
        restaurantName: 'Nawa Grill',
        restaurantLogo:
            'https://images.unsplash.com/photo-1556740749-887f6717d7e4?w=200',
        mealId: 301,
        mealName: 'Smoked Beef Bowl',
        mealPrice: 14.9,
        mealDescription: 'Slow-smoked beef, saffron rice, garlic yogurt.',
        mealCategory: 'Popular',
        mealRating: 4.8,
        reviewCount: 1280,
        distanceLabel: '1.2 km',
        views: 48200,
        likes: 9200,
        comments: 540,
        shares: 320,
        isLiked: false,
      ),
      MealReel(
        id: 2,
        videoUrl: _videoC,
        hlsUrl: null,
        thumbnailUrl: _thumb,
        previewGifUrl: null,
        duration: 10,
        restaurantId: 11,
        restaurantName: 'Nawa Grill',
        restaurantLogo:
            'https://images.unsplash.com/photo-1556740749-887f6717d7e4?w=200',
        mealId: 302,
        mealName: 'Charcoal Chicken Wrap',
        mealPrice: 8.5,
        mealDescription: 'Flame-charred chicken, pickles, tahini sauce.',
        mealCategory: 'Chef Choice',
        mealRating: 4.7,
        reviewCount: 860,
        distanceLabel: '1.2 km',
        views: 30100,
        likes: 5100,
        comments: 210,
        shares: 140,
        isLiked: true,
      ),
    ],
  ),
  ReelRestaurantGroup(
    restaurantId: 22,
    restaurantName: 'Basil Street',
    restaurantLogo:
        'https://images.unsplash.com/photo-1577219491135-ce391730fb2c?w=200',
    distanceLabel: '2.7 km',
    meals: const [
      MealReel(
        id: 3,
        videoUrl: _videoD,
        hlsUrl: null,
        thumbnailUrl: _thumb,
        previewGifUrl: null,
        duration: 9,
        restaurantId: 22,
        restaurantName: 'Basil Street',
        restaurantLogo:
            'https://images.unsplash.com/photo-1577219491135-ce391730fb2c?w=200',
        mealId: 401,
        mealName: 'Truffle Pasta Pot',
        mealPrice: 16.0,
        mealDescription: 'Fresh pasta, truffle cream, parmesan rain.',
        mealCategory: 'Trending',
        mealRating: 4.9,
        reviewCount: 2140,
        distanceLabel: '2.7 km',
        views: 62300,
        likes: 14700,
        comments: 860,
        shares: 500,
        isLiked: false,
      ),
      MealReel(
        id: 4,
        videoUrl: _videoB,
        hlsUrl: null,
        thumbnailUrl: _thumb,
        previewGifUrl: null,
        duration: 11,
        restaurantId: 22,
        restaurantName: 'Basil Street',
        restaurantLogo:
            'https://images.unsplash.com/photo-1577219491135-ce391730fb2c?w=200',
        mealId: 402,
        mealName: 'Pesto Burrata Toast',
        mealPrice: 12.2,
        mealDescription: 'Wood toast, basil pesto, burrata center.',
        mealCategory: 'New',
        mealRating: 4.6,
        reviewCount: 712,
        distanceLabel: '2.7 km',
        views: 24400,
        likes: 3600,
        comments: 120,
        shares: 88,
        isLiked: false,
      ),
    ],
  ),
];
