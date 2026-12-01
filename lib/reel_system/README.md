Reel System (UNIQQUE + Cloudflare R2)

TikTok-style meal reels fed by the Laravel API. Videos are stored on Cloudflare R2
(S3-compatible API) and played from the bucket public URL / custom domain.

Entry widget:
- pages/reel_feed_page.dart (ReelFeedPage)
- widgets/reels_home_section.dart (home CTA)

API:
- GET /api/v1/reels — feed (groups by restaurant)
- POST /api/v1/reels/{id}/like — toggle like (client JWT)
- POST /api/v1/reels/{id}/view — track watch time

Dashboard:
- Super-admin Reels page uploads MP4/WebM + optional thumbnail to R2.
