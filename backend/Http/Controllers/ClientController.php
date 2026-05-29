<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use App\Models\Business_Owner;
use App\Models\Business_Type;
use App\Models\Category;
use App\Models\Subcategory;
use Illuminate\Support\Facades\Validator; 
use App\Models\Order;
use App\Models\OrderCancellation;
use App\Models\OwnerProductListing;
use App\Models\Offer;
use App\Services\PricingEngine;



class ClientController extends Controller
{
    // get business types for app bar navigation
    public function getBusinessTypes()
    {
        $businessTypes = \App\Models\Business_Type::all();
        return response()->json($businessTypes);
    }

      // Get subcategories for one selected business type (lightweight flow for app).
    public function getSubcategoriesByBusinessType(int $businessTypeId, Request $request)
    {
        $type = Business_Type::query()->find($businessTypeId);

        $language = strtolower((string) $request->header('Accept-Language', 'ar'));
        if (!in_array($language, ['ar', 'en', 'fr'], true)) {
            $language = 'ar';
        }

        if (!$type) {
            return response()->json([
                'success' => false,
                'message' => 'Business type not found',
            ], 404);
        }

        $subcategories = Subcategory::query()
            ->where('business_type_id', $businessTypeId)
            ->where('is_active', true)
            ->orderBy('name')
            ->with(['translations' => function ($q) use ($language) {
                $q->whereIn('language', [$language, 'ar'])
                  ->select('id', 'subcategory_id', 'language', 'name', 'image');
            }])
            ->get();

        $subcategories = $subcategories->map(function ($subcategory) use ($language) {
            $translation = $subcategory->translations->firstWhere('language', $language)
                ?? $subcategory->translations->firstWhere('language', 'ar')
                ?? $subcategory->translations->first();

            return [
                'id' => $subcategory->id,
                'name' => $translation?->name ?? $subcategory->name,
                'image' => $translation?->image ?? $subcategory->image,
                'business_type_id' => $subcategory->business_type_id,
            ];
        });

        $hasActiveOffers = count($this->getActiveOfferStoresByBusinessType($businessTypeId)) > 0;

        $subcategories = $subcategories->filter(function ($sub) use ($hasActiveOffers) {
            $isOffresRow = in_array(strtolower(trim($sub['name'] ?? $sub->name ?? '')), ['offers', 'offres']);
            return !$isOffresRow || $hasActiveOffers;
        })->values();

        return response()->json([
            'success' => true,
            'business_type' => [
                'id' => $type->id,
                'type_name' => $type->type_name,
            ],
            'data' => $subcategories,
        ]);
    }


    // Get business owners for one selected type + selected subcategory.
    public function getBusinessOwnersByTypeAndSubcategory(int $businessTypeId, int $subcategoryId, Request $request)
    {
        $type = Business_Type::query()->find($businessTypeId);

        if (!$type) {
            return response()->json([
                'success' => false,
                'message' => 'Business type not found',
            ], 404);
        }

        $subcategory = Subcategory::query()
            ->where('id', $subcategoryId)
            ->where('business_type_id', $businessTypeId)
            ->where('is_active', true)
            ->first();

        if (!$subcategory) {
            return response()->json([
                'success' => false,
                'message' => 'Subcategory not found for selected type',
            ], 404);
        }

        $perPage = (int) $request->query('per_page', 20);
        $perPage = max(1, min($perPage, 100));

        // Pre-fetch best active offer per owner for badge display.
        $offersByOwner = [];
        $activeOffers = Offer::query()
            ->activeNow()
            ->with('targets')
            ->get(['id', 'business_owner_id', 'type', 'value']);

        foreach ($activeOffers as $offer) {
            $targets = collect();

            if (!empty($offer->business_owner_id)) {
                $targets->push((int) $offer->business_owner_id);
            }
            foreach ($offer->targets as $t) {
                if ($t->target_type === 'owner') {
                    $targets->push((int) $t->target_id);
                }
            }

            foreach ($targets->unique() as $ownerId) {
                // Keep the highest-value offer per owner.
                if (!isset($offersByOwner[$ownerId]) || $offer->value > $offersByOwner[$ownerId]['value']) {
                    $offersByOwner[$ownerId] = ['type' => $offer->type, 'value' => $offer->value];
                }
            }
        }

        $owners = Business_Owner::query()
            ->with('user:id,number_phone')
            ->where('is_active', 1)
            ->where('business_type_id', $businessTypeId)
            ->whereHas('subcategories', function ($q) use ($subcategoryId) {
                $q->where('subcategories.id', $subcategoryId);
            })
            ->select([
                'id',
                'user_id',
                'business_name',
                'description',
                'avatar',
                'cover_image',
                'location',
                'opening_time',
                'closing_time',
                'is_active',
                'is_available',
                'business_type_id',
            ])
            ->orderBy('business_name')
            ->paginate($perPage)
            ->through(function ($owner) use ($offersByOwner) {
                $offer = $offersByOwner[$owner->id] ?? null;
                $hasActiveOffers = $offer !== null;
                $offerBadgeText = null;

                if ($offer) {
                    $offerBadgeText = $offer['type'] === 'percent'
                        ? '-' . (int) $offer['value'] . '%'
                        : '-' . number_format((float) $offer['value'], 2) . ' DA';
                }

                return [
                    'id' => $owner->id,
                    'business_name' => $owner->business_name,
                    'description' => $owner->description,
                    'avatar' => $owner->avatar,
                    'cover_image' => $owner->cover_image,
                    'location' => $owner->location,
                    'opening_time' => $owner->opening_time,
                    'closing_time' => $owner->closing_time,
                    'is_active' => $owner->is_active,
                    'is_available' => $owner->is_available,
                    'has_active_offers' => $hasActiveOffers,
                    'offer_badge_text' => $offerBadgeText,
                ];
            });

        return response()->json([
            'success' => true,
            'data' => $owners,
        ]);
    }
    // List all business owners with user info and categories and the business type

    // public function getBusinessOwners(Request $request)
    
    //     {
    //     $owners = Business_Owner::with(['user', 'categories', 'businessType'])->where('is_active',1)->get();
    //     return response()->json($owners);
    // }
    public function getBusinessOwners(Request $request)
    {
        $businessOwners = \App\Models\Business_Owner::with('user' , 'categories', 'businessType')->where('is_active',1)->get()->map(function ($owner) {
            return [
                'id' => $owner->id,
                'business_name' => $owner->business_name,
                'business_type' => $owner->businessType->type_name ?? null,
                'description' => $owner->description,
                'avatar' => $owner->avatar,
                'location' => $owner->location,
                'opening_time' => $owner->opening_time,
                'closing_time' => $owner->closing_time,
                'cover_image' => $owner->cover_image,
                'is_active' => $owner->is_active,
                'is_available' => $owner->is_available,
                'role_id' => $owner->user->role_id ?? null,
                'categories' => $owner->categories->pluck('name'),
            ];
        });

        return response()->json($businessOwners);
    }

    // Get one or many businesses by ID(s): /api/businesses?id=1 or /api/businesses?ids=1,2,3
    public function getBusinesses(Request $request)
    {
        $rawIds = $request->query('ids');
        $singleId = $request->query('id');

        $ids = [];

        if (is_array($rawIds)) {
            foreach ($rawIds as $id) {
                $parsed = (int) $id;
                if ($parsed > 0) {
                    $ids[] = $parsed;
                }
            }
        } elseif (is_string($rawIds) && trim($rawIds) !== '') {
            foreach (explode(',', $rawIds) as $id) {
                $parsed = (int) trim($id);
                if ($parsed > 0) {
                    $ids[] = $parsed;
                }
            }
        }

        if ($singleId !== null && $singleId !== '') {
            $parsedSingleId = (int) $singleId;
            if ($parsedSingleId > 0) {
                $ids[] = $parsedSingleId;
            }
        }

        $ids = array_values(array_unique($ids));

        if (count($ids) === 0) {
            return response()->json([
                'success' => true,
                'data' => [],
                'count' => 0,
            ]);
        }

        $businesses = Business_Owner::query()
            ->with(['user:id,number_phone', 'categories:id,name', 'businessType:id,type_name'])
            ->where('is_active', 1)
            ->whereIn('id', $ids)
            ->get()
            ->map(function ($owner) {
                return [
                    'id' => $owner->id,
                    'business_name' => $owner->business_name,
                    'business_type' => $owner->businessType->type_name ?? null,
                    'description' => $owner->description,
                    'avatar' => $owner->avatar,
                    'location' => $owner->location,
                    'opening_time' => $owner->opening_time,
                    'closing_time' => $owner->closing_time,
                    'cover_image' => $owner->cover_image,
                    'is_active' => $owner->is_active,
                    'is_available' => $owner->is_available,
                    'number_phone' => $owner->user->number_phone ?? null,
                    'categories' => $owner->categories->pluck('name')->values(),
                    'rating' => $owner->avg_rating ?? 0,
                ];
            })
            ->values();

        return response()->json([
            'success' => true,
            'data' => $businesses,
            'count' => $businesses->count(),
        ]);
    }

// Unified search endpoint for mobile app: products + restaurants + categories
    // GET /api/search?q=burger&limit=8
    public function search(Request $request)
    {
        $query = trim((string) $request->query('q', ''));
        $limit = max(1, min((int) $request->query('limit', 8), 20));
        $pricingEngine = new PricingEngine();
        $appliedOfferIds = [];

        $restaurants = Business_Owner::query()
            ->with(['businessType:id,type_name', 'categories:id,name'])
            ->where('is_active', 1)
            ->when($query !== '', function ($q) use ($query) {
                $q->where(function ($inner) use ($query) {
                    $inner->where('business_name', 'LIKE', '%' . $query . '%')
                        ->orWhere('description', 'LIKE', '%' . $query . '%')
                        ->orWhere('location', 'LIKE', '%' . $query . '%')
                        ->orWhereHas('categories', function ($cat) use ($query) {
                            $cat->where('name', 'LIKE', '%' . $query . '%');
                        });
                });
            })
            ->orderByDesc('avg_rating')
            ->limit($limit)
            ->get()
            ->map(function ($owner) {
                return [
                    'id' => $owner->id,
                    'business_name' => $owner->business_name,
                    'business_type' => $owner->businessType->type_name ?? null,
                    'business_type_id' => $owner->business_type_id,
                    'description' => $owner->description,
                    'avatar' => $owner->avatar,
                    'cover_image' => $owner->cover_image,
                    'location' => $owner->location,
                    'opening_time' => $owner->opening_time,
                    'closing_time' => $owner->closing_time,
                    'is_active' => $owner->is_active,
                    'is_available' => $owner->is_available,
                    'categories' => $owner->categories->pluck('name')->values(),
                    'rating' => (float) ($owner->avg_rating ?? 0),
                ];
            })
            ->values();

        $products = OwnerProductListing::query()
            ->with([
                'product:id,name,image,category_id,price',
                'product.category:id,name,business_type_id',
                'businessOwner:id,business_name,avatar,cover_image,location,is_active,is_available,avg_rating,opening_time,closing_time,business_type_id',
            ])
            ->where('is_active', 1)
            ->whereHas('businessOwner', function ($q) {
                $q->where('is_active', 1);
            })
            ->when($query !== '', function ($q) use ($query) {
                $q->where(function ($inner) use ($query) {
                    $inner->whereHas('product', function ($productQ) use ($query) {
                        $productQ->where('name', 'LIKE', '%' . $query . '%')
                            ->orWhereHas('category', function ($catQ) use ($query) {
                                $catQ->where('name', 'LIKE', '%' . $query . '%');
                            });
                    })->orWhereHas('businessOwner', function ($ownerQ) use ($query) {
                        $ownerQ->where('business_name', 'LIKE', '%' . $query . '%');
                    });
                });
            })
            ->orderByDesc('id')
            ->limit($limit)
            ->get()
            ->map(function ($listing) use ($pricingEngine, &$appliedOfferIds) {
                $product = $listing->product;
                $owner = $listing->businessOwner;
                $basePrice = (float) ($listing->base_price ?? $product->price ?? 0);

                $offerResult = $pricingEngine->applyBestItemOffer($basePrice, [
                    'listing_id' => $listing->id,
                    'category_id' => $product->category_id ?? null,
                    'business_owner_id' => $owner->id ?? null,
                ]);

                if (!empty($offerResult['offer_id'])) {
                    $appliedOfferIds[(int) $offerResult['offer_id']] = true;
                }

                return [
                    'id' => $product->id ?? null,
                    'name' => $product->name ?? null,
                    'image' => $product->image ?? null,
                    'price' => round((float) $offerResult['final_line_total'], 2),
                    'base_price' => round($basePrice, 2),
                    'discount_amount' => round((float) $offerResult['discount'], 2),
                    'final_price' => round((float) $offerResult['final_line_total'], 2),
                    'applied_offer_id' => $offerResult['offer_id'],
                    'has_offer' => !empty($offerResult['offer_id']),
                    'offer_target_type' => $offerResult['offer_target_type'] ?? null,
                    'offer_target_name' => $offerResult['offer_target_name'] ?? null,
                    'category' => [
                        'id' => $product->category->id ?? null,
                        'name' => $product->category->name ?? null,
                        'business_type_id' => $product->category->business_type_id ?? null,
                    ],
                    'business_owner' => [
                        'id' => $owner->id ?? null,
                        'business_name' => $owner->business_name ?? null,
                        'avatar' => $owner->avatar ?? null,
                        'cover_image' => $owner->cover_image ?? null,
                        'location' => $owner->location ?? null,
                        'opening_time' => $owner->opening_time ?? null,
                        'closing_time' => $owner->closing_time ?? null,
                        'is_active' => $owner->is_active ?? 0,
                        'is_available' => $owner->is_available ?? 0,
                        'rating' => (float) ($owner->avg_rating ?? 0),
                        'business_type_id' => $owner->business_type_id ?? null,
                    ],
                ];
            })
            ->filter(fn($item) => !empty($item['id']) && !empty($item['business_owner']['id']))
            ->values();

        $offersById = Offer::query()
            ->whereIn('id', array_keys($appliedOfferIds))
            ->get(['id', 'name', 'type', 'value'])
            ->keyBy('id');

        $products = $products->map(function ($item) use ($offersById) {
            $offer = !empty($item['applied_offer_id']) ? ($offersById[$item['applied_offer_id']] ?? null) : null;

            $item['offer'] = $offer ? [
                'id' => $offer->id,
                'name' => $offer->name,
                'type' => $offer->type,
                'value' => (float) $offer->value,
                'category_name' => ($item['offer_target_type'] ?? null) === 'category' ? ($item['offer_target_name'] ?? null) : null,
                'product_name' => ($item['offer_target_type'] ?? null) === 'listing' ? ($item['offer_target_name'] ?? null) : null,
            ] : null;

            return $item;
        })->values();

        $categories = Category::query()
            ->withCount('businessOwners')
            ->when($query !== '', function ($q) use ($query) {
                $q->where('name', 'LIKE', '%' . $query . '%');
            })
            ->orderByDesc('business_owners_count')
            ->limit($limit)
            ->get()
            ->map(function ($category) {
                return [
                    'id' => $category->id,
                    'name' => $category->name,
                    'image' => $category->image,
                    'business_type_id' => $category->business_type_id,
                    'business_owners_count' => (int) ($category->business_owners_count ?? 0),
                ];
            })
            ->values();

        $categoryIds = $categories->pluck('id')->filter()->values()->all();

        $categoryOffers = Offer::query()
            ->activeNow()
            ->with(['targets'])
            ->whereHas('targets', function ($q) use ($categoryIds) {
                $q->where('target_type', 'category')->whereIn('target_id', $categoryIds);
            })
            ->get(['id', 'business_owner_id', 'name', 'type', 'value']);

        $offersByCategoryId = [];
        foreach ($categoryOffers as $offer) {
            foreach ($offer->targets as $target) {
                if ($target->target_type !== 'category') {
                    continue;
                }

                $categoryId = (int) $target->target_id;
                if (!in_array($categoryId, $categoryIds, true)) {
                    continue;
                }

                $offersByCategoryId[$categoryId] ??= [];
                $offersByCategoryId[$categoryId][] = [
                    'id' => $offer->id,
                    'name' => $offer->name,
                    'type' => $offer->type,
                    'value' => (float) $offer->value,
                    'business_owner_id' => $offer->business_owner_id,
                ];
            }
        }

        $categories = $categories->map(function ($category) use ($offersByCategoryId) {
            $offers = $offersByCategoryId[(int) $category['id']] ?? [];
            $category['has_offers'] = !empty($offers);
            $category['offers'] = array_values($offers);
            return $category;
        })->values();

        $trendDays = max(1, min((int) $request->query('trend_days', 7), 90));
        $fromDate = now()->subDays($trendDays);

        // Real trending sources from completed user behavior (orders), not guessed names.
        $topProductTerms = DB::table('order_items')
            ->join('orders', 'orders.id', '=', 'order_items.order_id')
            ->join('products', 'products.id', '=', 'order_items.product_id')
            ->where('orders.created_at', '>=', $fromDate)
            ->groupBy('products.id', 'products.name')
            ->orderByRaw('SUM(order_items.quantity) DESC')
            ->limit(5)
            ->pluck('products.name')
            ->toArray();

        $topRestaurantTerms = DB::table('order_items')
            ->join('orders', 'orders.id', '=', 'order_items.order_id')
            ->join('business_owners', 'business_owners.id', '=', 'order_items.business_owner_id')
            ->where('orders.created_at', '>=', $fromDate)
            ->groupBy('business_owners.id', 'business_owners.business_name')
            ->orderByRaw('COUNT(order_items.id) DESC')
            ->limit(5)
            ->pluck('business_owners.business_name')
            ->toArray();

        $topCategoryTerms = DB::table('order_items')
            ->join('orders', 'orders.id', '=', 'order_items.order_id')
            ->join('products', 'products.id', '=', 'order_items.product_id')
            ->join('categories', 'categories.id', '=', 'products.category_id')
            ->where('orders.created_at', '>=', $fromDate)
            ->groupBy('categories.id', 'categories.name')
            ->orderByRaw('COUNT(order_items.id) DESC')
            ->limit(5)
            ->pluck('categories.name')
            ->toArray();

        $trendingSearches = collect(array_merge(
            $topProductTerms,
            $topRestaurantTerms,
            $topCategoryTerms,
            $categories->pluck('name')->take(4)->toArray(),
            $restaurants->pluck('business_name')->take(4)->toArray(),
            $products->pluck('name')->take(4)->toArray()
        ))->filter()->unique()->take(10)->values();

        return response()->json([
            'success' => true,
            'query' => $query,
            'results' => [
                'products' => $products,
                'restaurants' => $restaurants,
                'categories' => $categories,
            ],
            'trending' => [
                'searches' => $trendingSearches,
                'products' => $products->take(6)->values(),
                'restaurants' => $restaurants->take(6)->values(),
                'categories' => $categories->take(8)->values(),
            ],
            'counts' => [
                'products' => $products->count(),
                'restaurants' => $restaurants->count(),
                'categories' => $categories->count(),
            ],
        ]);
    }


public function markAsSkipped($orderId)
{
    try {
        $order = \App\Models\Order::find($orderId);

        if (!$order) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.error_not_found',
            ], 404);
        }

        $order->is_rated = 'skipped';
        $order->save();

        return response()->json([
            'success' => true,
            'message_key' => 'api.success_marked_skipped',
            'data' => [
                'order_id' => $order->id,
                'is_rated' => $order->is_rated,
            ]
        ]);

    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_mark_skipped_failed',
        ], 500);
    }
}


public function rate(Request $request)
{
    $validator = Validator::make($request->all(), [
        'driver_id' => 'nullable|exists:delivery_drivers,id',
        'order_id' => 'nullable|exists:orders,id',
        'owner_id' => 'nullable|exists:business_owners,id',
        'rating' => 'required|integer|between:1,5',
        'comment' => 'nullable|string|max:255',
    ]);

    if ($validator->fails()) {
        $firstError = strtolower($validator->errors()->first());
        $errorKey = $this->convertToErrorKey($firstError);

        return response()->json([
            'success' => false,
            'error_key' => $errorKey,
        ], 422);
    }

    $validated = $validator->validated();
    $clientId = auth()->user()->client->id ?? null;

    DB::beginTransaction();

    try {
        // تقييم سائق التوصيل
        if (!empty($validated['driver_id'])) {
            $review = new \App\Models\Review();
            $review->client_id = $clientId;
            $review->driver_id = $validated['driver_id'];
            $review->owner_id = null;
            $review->rating = $validated['rating'];
            $review->comment = $validated['comment'] ?? null;
            $review->save();

            // تحديث حالة الطلب
            if (!empty($validated['order_id'])) {
                $order = \App\Models\Order::find($validated['order_id']);
                if ($order) {
                    $order->is_rated = 'rated';
                    $order->save();
                }
            }

            // تحديث متوسط التقييم للسائق
            $deliveryDriver = \App\Models\Delivery_Driver::findOrFail($validated['driver_id']);
            $averageRating = $deliveryDriver->reviews()->avg('rating');
            $deliveryDriver->avg_rating = round($averageRating, 1);
            $deliveryDriver->save();
        }

        // تقييم صاحب العمل
        if (!empty($validated['owner_id'])) {
            $review = new \App\Models\Review();
            $review->client_id = $clientId;
            $review->owner_id = $validated['owner_id'];
            $review->driver_id = null;
            $review->rating = $validated['rating'];
            $review->comment = $validated['comment'] ?? null;
            $review->save();

            // تحديث متوسط التقييم لصاحب العمل
            $businessOwner = \App\Models\Business_Owner::findOrFail($validated['owner_id']);
            $averageRating = $businessOwner->reviews()->avg('rating');
            $businessOwner->avg_rating = round($averageRating, 1);
            $businessOwner->save();
        }

        DB::commit();

        return response()->json([
            'success' => true,
            'message_key' => 'api.success_review_submitted',
        ], 201);

    } catch (\Exception $e) {
        DB::rollBack();
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_review_submission_failed',
        ], 500);
    }
}



    // get last order of client with status delivered
    public function getLastOrder(Request $request)
    {
        $clientId = auth()->user()->client->id;
        $lastOrder = \App\Models\Order::where('client_id', $clientId)
            ->where('status', 'delivered')
            ->where('is_rated', 'pending')
            ->orderBy('created_at', 'desc')
            ->first();

        return response()->json([
          'order_id' => $lastOrder ? $lastOrder->id : null,
           'display_id' => (int) ($lastOrder ? $lastOrder->order_id : 0),
          'driver_id' => $lastOrder ? $lastOrder->delivery_driver_id : null,
          'name' => $lastOrder && $lastOrder->deliveryDriver ? $lastOrder->deliveryDriver->user->name : null,
          'avatar' => $lastOrder ? $lastOrder->deliveryDriver->avatar : null
        ]);
    }
    
    
public function cancelOrder(Request $request, $orderId)
  {
      // التحقق من reason
      $validator = Validator::make($request->all(), [
          'reason' => 'nullable|string|max:500',
      ]);

      if ($validator->fails()) {
          return response()->json([
              'success' => false,
              'error_key' => 'api.error_cancel_reason_required',
          ], 422);
      }

      // تحديد من يلغي الطلب: Client أو DeliveryDriver
      $authUser = auth()->user();
      $cancellable = $authUser?->client ?? $authUser?->deliveryDriver;

      if (!$cancellable) {
          return response()->json([
              'success' => false,
              'error_key' => 'api.error_unauthorized_action',
          ], 403);
      }

      // البحث عن الطلب بالحالة pending فقط
      $order = Order::where('id', $orderId)
          ->whereIn('status', ['pending', 'accepted']) // السماح بالحالتين
          ->first();

      if (!$order) {
          return response()->json([
              'success' => false,
              'error_key' => 'api.error_order_not_found',
          ], 404);
      }

      // تنفيذ التغيير داخل transaction
      DB::transaction(function () use ($order, $cancellable, $request) {
          $order->update(['status' => 'cancelled']);

          OrderCancellation::create([
              'order_id' => $order->id,
              'cancellable_id' => $cancellable->id,
              'cancellable_type' => get_class($cancellable),
              'reason' => $request->reason,
              'cancelled_at' => now(),
          ]);
      });

      return response()->json([
          'success' => true,
          'message_key' => 'api.success_order_canceled',
      ]);
  }

private function getActiveOfferStoresByBusinessType(int $businessTypeId)
{
    $activeOffers = Offer::query()
        ->activeNow()
        ->with(['targets'])
        ->get(['id', 'business_owner_id']);

    $ownerIds = [];

    foreach ($activeOffers as $offer) {
        if (!empty($offer->business_owner_id)) {
            $ownerIds[] = (int) $offer->business_owner_id;
        }

        foreach ($offer->targets as $target) {
            if ($target->target_type === 'owner') {
                $ownerIds[] = (int) $target->target_id;
            }
        }
    }

    $ownerIds = array_values(array_unique(array_filter($ownerIds, fn($id) => $id > 0)));

    if (empty($ownerIds)) {
        return [];
    }

    return Business_Owner::query()
        ->whereIn('id', $ownerIds)
        ->where('business_type_id', $businessTypeId)
        ->where('is_active', 1)
        ->orderBy('business_name')
        ->get(['id', 'business_name'])
        ->map(fn($owner) => [
            'id' => (int) $owner->id,
            'name' => $owner->business_name,
        ])
        ->values();
}
  
    private function convertToErrorKey(string $message): string
{
    $msg = strtolower($message);

    /* ================= Validation errors ================= */

    // Required
    if (str_contains($msg, 'required')) {
        if (str_contains($msg, 'phone')) return 'api.error_phone_required';
        if (str_contains($msg, 'new_number_phone')) return 'api.error_new_number_phone_required';
        if (str_contains($msg, 'fcm_token')) return 'api.error_fcm_token_required';
        if (str_contains($msg, 'password')) return 'api.error_password_required';
        if (str_contains($msg, 'current_password')) return 'api.error_current_password_required';
        if (str_contains($msg, 'new_password')) return 'api.error_new_password_required';
        if (str_contains($msg, 'name')) return 'api.error_name_required';
        if (str_contains($msg, 'firebase')) return 'api.error_firebase_uid_required';
        if (str_contains($msg, 'avatar')) return 'api.error_avatar_required';
        if (str_contains($msg, 'rating')) return 'api.error_rating_required'; // new
    }

    // Unique
    if (str_contains($msg, 'unique')) {
        if (str_contains($msg, 'phone')) return 'api.error_phone_already_taken';
    }

    // Exists
    if (str_contains($msg, 'exists')) {
        if (str_contains($msg, 'phone')) return 'api.error_phone_not_found';
        if (str_contains($msg, 'driver')) return 'api.error_driver_not_found'; // new
        if (str_contains($msg, 'order')) return 'api.error_order_not_found'; // new
        if (str_contains($msg, 'owner')) return 'api.error_owner_not_found'; // new
    }

    // Min / Max / Length / Between
    if (str_contains($msg, 'at least') || str_contains($msg, 'minimum')) {
        if (str_contains($msg, 'password')) return 'api.error_password_min';
    }
    if (str_contains($msg, 'maximum') || str_contains($msg, 'max')) {
        if (str_contains($msg, 'name')) return 'api.error_name_max';
        if (str_contains($msg, 'avatar')) return 'api.error_avatar_max';
        if (str_contains($msg, 'comment')) return 'api.error_comment_max'; // new
    }
    if (str_contains($msg, 'between')) {
        if (str_contains($msg, 'rating')) return 'api.error_rating_between'; // new
    }

    // Confirmed
    if (str_contains($msg, 'confirmation')) {
        if (str_contains($msg, 'password')) return 'api.error_password_confirmation';
    }

    // Image validation
    if (str_contains($msg, 'image')) {
        if (str_contains($msg, 'avatar')) return 'api.error_avatar_invalid';
    }

    /* ================= Authentication errors ================= */
    if (str_contains($msg, 'credentials') || str_contains($msg, 'login') || str_contains($msg, 'invalid')) {
        return 'api.error_invalid_credentials';
    }

    /* ================= Fallback ================= */
    return 'api.error';
}


}
