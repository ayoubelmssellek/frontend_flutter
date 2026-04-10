Reel System (Mock)

This folder contains a TikTok-style food reels feature built with mock data.
Backend hooks are intentionally minimal so you can connect Laravel endpoints later.

Entry widget:
- pages/reel_feed_page.dart (ReelFeedPage)

Current behavior:
- Vertical swipe: switch restaurants.
- Horizontal swipe: switch meals inside the same restaurant.
- Full-screen autoplay loop videos.
- Top overlay with location/filter/search controls.
- Right floating action rail (like/comment/share) with bounce feedback.
- Bottom info/action overlay with menu, add-to-cart, and price.
- Bottom navigation bar with Feed highlighted.
- Skeleton loading state while fetching mock reels.

Integration hint:
- Open this page from your app using Navigator.push(... const ReelFeedPage()).
- Replace ReelRepository mock methods with API calls later.
