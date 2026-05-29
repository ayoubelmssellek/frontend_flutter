<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\User;
use App\Models\Delivery_Driver;
use App\Models\Business_Owner;
use App\Models\Order;
use App\Models\DeliveryFee;
use Illuminate\Support\Facades\Validator; 


class AdminController extends Controller
{

   public function getPendingDeliveryDrivers()
   {
       $drivers = User::where('role_id', 3)->where('status', 'pending')->with('deliveryDriver')->get();
       return response()->json($drivers);
   }

public function approveDeliveryMan($id)
{
    $user = User::with('deliveryDriver')->findOrFail($id);

    if ($user->role_id != 3) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_not_a_partner'
        ], 400);
    }

    if ($user->deliveryDriver) {
        $user->deliveryDriver->is_active = true;
        $user->deliveryDriver->save();
    }

    $user->status = 'approved';
    $user->save();

    // ✅ Return consistent structure with success flag
    return response()->json([
        'success' => true,
        'message_key' => 'api.success_driver_approved'
    ]);
}
// get approved delivery drivers 
public function getApprovedDeliveryDrivers()
{
    $drivers = User::where('role_id', 3)
       ->whereIn('status', ['approved','banned','unverified','rejected'])
        ->with('deliveryDriver.reviews')
        ->get()
        ->map(function ($driver) {
            $reviews = $driver->deliveryDriver ? $driver->deliveryDriver->reviews : collect();

            // Use the stored avg_rating from the database instead of calculating
            $averageRating = $driver->deliveryDriver ? $driver->deliveryDriver->avg_rating : null;

            return [
                'id' => $driver->id,
                'name' => $driver->name,
                'number_phone' => $driver->number_phone,
                'status' => $driver->status,
                'is_active' => $driver->deliveryDriver ? $driver->deliveryDriver->is_active : null,
                'avatar' => $driver->deliveryDriver ? $driver->deliveryDriver->avatar : null,
                'avg_rating' => $averageRating, // This now uses the stored value
            ];
        });

    return response()->json($drivers);
}

public function updateDeliveryDriversAvgRating(Request $request, $driverId)
{
    // Validation بالـ keys
    $validator = Validator::make($request->all(), [
        'avg_rating' => 'required|numeric|min:1|max:5',
    ]);

    if ($validator->fails()) {
        $firstError = strtolower($validator->errors()->first());
        $errorKey = $this->convertToErrorKey($firstError);

        return response()->json([
            'success' => false,
            'error_key' => $errorKey,
        ], 422);
    }

    try {
        $driver = Delivery_Driver::where('user_id', $driverId)->first();

        if (!$driver) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.error_not_found',
            ], 404);
        }

        $driver->avg_rating = $request->avg_rating;
        $driver->save();

        return response()->json([
            'success' => true,
            'message_key' => 'api.success_avg_rating_updated',
        ]);

    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_avg_rating_update_failed',
        ], 500);
    }
}

 // reject delivery driver
public function rejectDeliveryMan($id)
{
    $user = User::with('deliveryDriver')->findOrFail($id);

    if ($user->role_id != 3) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_not_a_partner'
        ], 400);
    }

    if ($user->deliveryDriver) {
        $user->deliveryDriver->is_active = false;
        $user->deliveryDriver->save();
    }

    $user->status = 'rejected';
    $user->save();

    return response()->json([
        'success' => true,
        'message_key' => 'api.success_driver_rejected'
    ]);
}
    // delivery men statistics
    public function deliveryMenStatistics()
    {
        $totalDrivers = User::where('role_id', 3)->count();
        $approvedDrivers = User::where('role_id', 3)->where('status', 'approved')->count();
        $pendingDrivers = User::where('role_id', 3)->where('status', 'pending')->count();
        $rejectedDrivers = User::where('role_id', 3)->where('status', 'rejected')->count();

        return response()->json([
            'total_drivers' => $totalDrivers,
            'approved_drivers' => $approvedDrivers,
            'pending_drivers' => $pendingDrivers,
            'rejected_drivers' => $rejectedDrivers,
        ]);
    }

    // get all delevry drivers statistics (accepted orders , delivered orders && reviews : rating ) in (today , this week , this month)
    // public function deliveryDriverStats()
    // {
    //     // جلب جميع السائقين مع user و reviews
    //     $drivers = Delivery_Driver::with('user', 'reviews')->get();

    //     // حساب التواريخ
    //     $today = now()->startOfDay();
    //     $week = now()->startOfWeek();
    //     $month = now()->startOfMonth();

    //     // تجهيز القائمة
    //     $stats = $drivers->map(function ($driver) use ($today, $week, $month) {

    //         // استعلام مشترك للطلبات
    //         $orders = Order::where('delivery_driver_id', $driver->id);

    //         // جلب جميع التقييمات الخاصة بالسائق
    //         $reviews = $driver->reviews->map(function ($review) {
    //             return [
    //                 'rating'     => $review->rating,
    //                 'comment'    => $review->comment,
    //                 'created_at' => $review->created_at,
    //             ];
    //         });

    //         return [
    //             'driver_id'   => $driver->id,
    //             'driver_name' => $driver->user->name ?? null,
    //             'avatar'      => $driver->avatar ?? null,

    //             // تقييم السائق الفردي + المتوسط
    //             'admin_rating'  => $driver->avg_rating ? round($driver->avg_rating, 2) : 0,
    //             'reviews'     => $reviews,

    //             // -----------------------------------------------------
    //             // اليوم
    //             // -----------------------------------------------------
    //             'today' => [
    //                 'accepted_orders' => (clone $orders)
    //                     ->where('status', 'accepted')
    //                     ->where('created_at', '>=', $today)
    //                     ->count(),

    //                 'delivered_orders' => (clone $orders)
    //                     ->where('status', 'delivered')
    //                     ->where('created_at', '>=', $today)
    //                     ->count(),
    //             ],

    //             // -----------------------------------------------------
    //             // هذا الأسبوع
    //             // -----------------------------------------------------
    //             'this_week' => [
    //                 'accepted_orders' => (clone $orders)
    //                     ->where('status', 'accepted')
    //                     ->where('created_at', '>=', $week)
    //                     ->count(),

    //                 'delivered_orders' => (clone $orders)
    //                     ->where('status', 'delivered')
    //                     ->where('created_at', '>=', $week)
    //                     ->count(),
    //             ],

    //             // -----------------------------------------------------
    //             // هذا الشهر
    //             // -----------------------------------------------------
    //             'this_month' => [
    //                 'accepted_orders' => (clone $orders)
    //                     ->where('status', 'accepted')
    //                     ->where('created_at', '>=', $month)
    //                     ->count(),

    //                 'delivered_orders' => (clone $orders)
    //                     ->where('status', 'delivered')
    //                     ->where('created_at', '>=', $month)
    //                     ->count(),
    //             ],
    //         ];
    //     });

    //     return response()->json([
    //         'status' => 'success',
    //         'data' => $stats
    //     ]);
    // }
/**
 * Get single delivery driver statistics by ID
 */
public function deliveryDriverStatsById($driverId)
{
    try {
        // جلب السائق المحدد مع user و reviews
        $driver = Delivery_Driver::with('user', 'reviews.client.user')
            ->where('user_id', $driverId)
            ->firstOrFail();

        // حساب التواريخ
        $today = now()->startOfDay();
        $week = now()->startOfWeek();
        $month = now()->startOfMonth();

        // تحضير إحصائيات السائق
        $stats = $this->prepareDriverStats($driver, $today, $week, $month);

        return response()->json([
            'success' => true,
            'data' => $stats,
        ]);

    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_not_found',
        ], 404);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_stats_failed',
        ], 500);
    }
}


    /**
     * Helper method to prepare driver statistics
     */
    private function prepareDriverStats($driver, $today, $week, $month)
    {
        // استعلام مشترك للطلبات
        $orders = Order::where('delivery_driver_id', $driver->id);

        $fees = DeliveryFee::first();
        $baseDeliveryFee = (float) ($fees->base_delivery_fee ?? 0);
        $additionalShopFee = (float) ($fees->additional_shop_fee ?? 0);
        $serviceFee = (float) ($fees->service_fee ?? 0);

        $year = now()->startOfYear();

        $periodStarts = [
            'today' => $today,
            'this_week' => $week,
            'this_month' => $month,
            'this_year' => $year,
        ];

        $driverCancellations = $driver->orderCancellations();

        $cancellationReasonsAllTime = (clone $driverCancellations)
            ->selectRaw("COALESCE(NULLIF(TRIM(reason), ''), 'No reason provided') as reason_label, COUNT(*) as reason_count")
            ->groupBy('reason_label')
            ->orderByDesc('reason_count')
            ->get()
            ->map(function ($row) {
                return [
                    'reason' => $row->reason_label,
                    'count' => (int) $row->reason_count,
                ];
            })
            ->values();

        $periodStats = collect($periodStarts)->mapWithKeys(function ($startAt, $periodKey) use ($orders, $driverCancellations, $baseDeliveryFee, $additionalShopFee, $serviceFee) {
            $acceptedOrders = (clone $orders)
                ->whereNotNull('accepted_date')
                ->where('accepted_date', '>=', $startAt)
                ->count();

            $deliveredOrdersCollection = (clone $orders)
                ->where('status', 'delivered')
                ->where('updated_at', '>=', $startAt)
                ->with(['items:id,order_id,business_owner_id'])
                ->get();

            $deliveredOrders = $deliveredOrdersCollection->count();

            $cancelledOrders = (clone $orders)
                ->where('status', 'cancelled')
                ->where('updated_at', '>=', $startAt)
                ->count();

            $cancelledByDriverQuery = (clone $driverCancellations)
                ->where('cancelled_at', '>=', $startAt);

            $cancelledByDriver = (clone $cancelledByDriverQuery)->count();

            $reasonBreakdown = (clone $cancelledByDriverQuery)
                ->selectRaw("COALESCE(NULLIF(TRIM(reason), ''), 'No reason provided') as reason_label, COUNT(*) as reason_count")
                ->groupBy('reason_label')
                ->orderByDesc('reason_count')
                ->get()
                ->map(function ($row) {
                    return [
                        'reason' => $row->reason_label,
                        'count' => (int) $row->reason_count,
                    ];
                })
                ->values();

            return [
                $periodKey => [
                    'accepted_orders' => $acceptedOrders,
                    'delivered_orders' => $deliveredOrders,
                    'cancelled_orders' => $cancelledOrders,
                    // Driver earnings = delivery fee + service fee (snapshot first, dashboard fallback if missing).
                    'earnings' => round((float) $deliveredOrdersCollection->sum(function ($order) use ($baseDeliveryFee, $additionalShopFee, $serviceFee) {
                        return $this->calculateDriverOrderEarnings($order, $baseDeliveryFee, $additionalShopFee, $serviceFee);
                    }), 2),
                    'cancelled_by_driver' => [
                        'count' => $cancelledByDriver,
                        'reasons' => $reasonBreakdown,
                    ],
                ],
            ];
        })->toArray();

        $deliveredOrdersAllTime = (clone $orders)
            ->where('status', 'delivered')
            ->with(['items:id,order_id,business_owner_id'])
            ->get();

        return [
            'driver_id'   => $driver->id,
            'driver_name' => $driver->user->name ?? null,
            'avatar'      => $driver->avatar ?? null,
            'totals' => [
                'accepted_orders' => (clone $orders)->whereNotNull('accepted_date')->count(),
                'delivered_orders' => $deliveredOrdersAllTime->count(),
                'cancelled_orders' => (clone $orders)->where('status', 'cancelled')->count(),
                'earnings' => round((float) $deliveredOrdersAllTime->sum(function ($order) use ($baseDeliveryFee, $additionalShopFee, $serviceFee) {
                    return $this->calculateDriverOrderEarnings($order, $baseDeliveryFee, $additionalShopFee, $serviceFee);
                }), 2),
                'cancelled_by_driver' => [
                    'count' => (clone $driverCancellations)->count(),
                    'reasons' => $cancellationReasonsAllTime,
                ],
            ],
            'today' => $periodStats['today'],
            'this_week' => $periodStats['this_week'],
            'this_month' => $periodStats['this_month'],
            'this_year' => $periodStats['this_year'],
        ];
    }

    /**
     * Driver earning per delivered order.
     * Priority:
     * 1) Order snapshot (delivery_fee + service_fee)
     * 2) Dynamic fallback from dashboard fees using number of shops in order.
     */
    private function calculateDriverOrderEarnings(Order $order, float $baseDeliveryFee, float $additionalShopFee, float $serviceFee): float
    {
        $snapshotDeliveryFee = (float) ($order->delivery_fee ?? 0);
        $snapshotServiceFee = (float) ($order->service_fee ?? 0);

        // Use snapshot only when it has meaningful value (> 0).
        // Some historical rows may have 0 defaults, so we fallback to dynamic pricing in that case.
        if ($snapshotDeliveryFee > 0 || $snapshotServiceFee > 0) {
            return $snapshotDeliveryFee + $snapshotServiceFee;
        }

        $shopsCount = 0;

        if (is_array($order->pricing_meta) && isset($order->pricing_meta['shops_count'])) {
            $shopsCount = (int) $order->pricing_meta['shops_count'];
        }

        if ($shopsCount <= 0 && $order->relationLoaded('items')) {
            $shopsCount = $order->items
                ->pluck('business_owner_id')
                ->filter()
                ->unique()
                ->count();

            // Old data may miss business_owner_id in order_items.
            // If order has any items, assume at least one shop.
            if ($shopsCount <= 0 && $order->items->count() > 0) {
                $shopsCount = 1;
            }
        }

        if ($shopsCount <= 0) {
            return 0.0;
        }

        $deliveryPart = $baseDeliveryFee;
        if ($shopsCount > 1) {
            $deliveryPart += ($shopsCount - 1) * $additionalShopFee;
        }

        return (float) ($deliveryPart + $serviceFee);
    }
    
    /**
 * Update driver status
 * PUT /admin/delivery-drivers/{driverId}/update-status
 */
public function updateDriverStatus(Request $request, $driverId)
{
    // Validation بالـ keys
    $validator = Validator::make($request->all(), [
        'status' => 'required|in:approved,pending,rejected,unverified,banned',
    ]);

    if ($validator->fails()) {
        $firstError = strtolower($validator->errors()->first());
        $errorKey = $this->convertToErrorKey($firstError);

        return response()->json([
            'success' => false,
            'error_key' => $errorKey,
        ], 422);
    }

    try {
        // العثور على السائق
        $driver = Delivery_Driver::where('user_id', $driverId)->firstOrFail();

        // تحديث حالة المستخدم
        $user = $driver->user;
        $user->status = $request->status;
        $user->save();

        return response()->json([
            'success' => true,
            'message_key' => 'api.status_updated',
            'data' => [
                'driver_id' => $driver->id,
                'user_id' => $user->id,
                'status' => $user->status,
                'name' => $user->name,
            ]
        ]);

    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_not_found',
        ], 404);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_status_update_failed',
        ], 500);
    }
}
/**
 * Update selected business owner operational fields (admin only)
 * PUT /admin/business-owners/{ownerId}/operational-fields
 */
public function updateBusinessOwnerOperationalFields(Request $request, $ownerId)
{
    $validator = Validator::make($request->all(), [
        'opening_time' => ['sometimes', 'required', 'regex:/^([01]\\d|2[0-3]):[0-5]\\d(:[0-5]\\d)?$/'],
        'closing_time' => ['sometimes', 'required', 'regex:/^([01]\\d|2[0-3]):[0-5]\\d(:[0-5]\\d)?$/'],
        'is_active' => ['sometimes', 'required', 'boolean'],
        'is_available' => ['sometimes', 'required', 'boolean'],
    ]);

    if ($validator->fails()) {
        $firstError = strtolower($validator->errors()->first());
        $errorKey = $this->convertToErrorKey($firstError);

        return response()->json([
            'success' => false,
            'error_key' => $errorKey,
        ], 422);
    }

    $data = $validator->validated();

    if (count($data) === 0) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_no_fields_to_update',
        ], 422);
    }

    try {
        $owner = Business_Owner::findOrFail($ownerId);

        $owner->fill($data);
        $owner->save();

        return response()->json([
            'success' => true,
            'message_key' => 'api.success_business_owner_operational_fields_updated',
            'data' => [
                'id' => $owner->id,
                'opening_time' => $owner->opening_time,
                'closing_time' => $owner->closing_time,
                'is_active' => (bool) $owner->is_active,
                'is_available' => (bool) $owner->is_available,
            ],
        ]);
    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_not_found',
        ], 404);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_business_owner_update_failed',
        ], 500);
    }
}

/**
 * Get all business owners operational fields (admin only)
 * GET /admin/business-owners/operational-fields
 */
public function getBusinessOwnerOperationalFields()
{
    try {
        $owners = Business_Owner::query()
            ->select([
                'id',
                'business_name',
                'cover_image',
                'opening_time',
                'closing_time',
                'is_active',
                'is_available',
            ])
            ->orderBy('business_name')
            ->get()
            ->map(function ($owner) {
                return [
                    'id' => $owner->id,
                    'business_name' => $owner->business_name,
                    'cover_image' => $owner->cover_image,
                    'opening_time' => $owner->opening_time,
                    'closing_time' => $owner->closing_time,
                    'is_active' => (bool) $owner->is_active,
                    'is_available' => (bool) $owner->is_available,
                ];
            })
            ->values();

        return response()->json([
            'success' => true,
            'data' => $owners,
            'count' => $owners->count(),
        ]);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_fetch_business_owner_failed',
        ], 500);
    }
}

/**
 * Get all reviews for one delivery driver (admin only)
 * GET /admin/delivery-driver-reviews/{driverId}
 */
public function deliveryDriverReviewsById($driverId)
{
    try {
        $driver = Delivery_Driver::with('reviews.client.user')
            ->where('user_id', $driverId)
            ->firstOrFail();

        $reviews = $driver->reviews
            ->where('rating', '>', 0)
            ->sortByDesc('created_at')
            ->values()
            ->map(function ($review) {
                return [
                    'rating' => (int) $review->rating,
                    'comment' => $review->comment,
                    'reviewer_name' => $review->client->user->name ?? 'Anonymous',
                    'created_at' => $review->created_at->toISOString(),
                ];
            });

        return response()->json([
            'success' => true,
            'driver_id' => (int) $driverId,
            'count' => $reviews->count(),
            'reviews' => $reviews,
        ]);
    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_not_found',
        ], 404);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_fetch_reviews_failed',
        ], 500);
    }
}

/**
 * Get comments-only reviews for one delivery driver (admin only)
 * GET /admin/delivery-driver-comments/{driverId}
 */
public function deliveryDriverCommentsById($driverId)
{
    try {
        $driver = Delivery_Driver::with('reviews.client.user')
            ->where('user_id', $driverId)
            ->firstOrFail();

        $comments = $driver->reviews
            ->where('rating', '>', 0)
            ->filter(function ($review) {
                return !empty($review->comment);
            })
            ->sortByDesc('created_at')
            ->values()
            ->map(function ($review) {
                return [
                    'rating' => (int) $review->rating,
                    'comment' => $review->comment,
                    'reviewer_name' => $review->client->user->name ?? 'Anonymous',
                    'created_at' => $review->created_at->toISOString(),
                ];
            });

        return response()->json([
            'success' => true,
            'driver_id' => (int) $driverId,
            'count' => $comments->count(),
            'comments' => $comments,
        ]);
    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_not_found',
        ], 404);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_fetch_comments_failed',
        ], 500);
    }
}

/**
 * Convert validation error message to error key (Admin only)
 */
private function convertToErrorKey(string $message): string
{
    $msg = strtolower($message);

    /* ================= avg_rating ================= */

    // avg_rating - required
    if (str_contains($msg, 'required') && str_contains($msg, 'avg')) {
        return 'api.error_avg_rating_required';
    }

    // avg_rating - numeric
    if (str_contains($msg, 'numeric') && str_contains($msg, 'avg')) {
        return 'api.error_avg_rating_numeric';
    }

    // avg_rating - min:1
    if (str_contains($msg, 'at least') && str_contains($msg, 'avg')) {
        return 'api.error_avg_rating_min';
    }

    // avg_rating - max:5
    if (str_contains($msg, 'greater than') && str_contains($msg, 'avg')) {
        return 'api.error_avg_rating_max';
    }

    /* ================= status ================= */

    // status - required
    if (str_contains($msg, 'required') && str_contains($msg, 'status')) {
        return 'api.error_status_required';
    }

    // status - invalid (in:)
    if (
        (str_contains($msg, 'invalid') || str_contains($msg, 'selected'))
        && str_contains($msg, 'status')
    ) {
        return 'api.error_status_invalid';
    }

    /* ================= business owner operational fields ================= */

    if (str_contains($msg, 'opening_time') && str_contains($msg, 'required')) {
        return 'api.error_opening_time_required';
    }
    if (str_contains($msg, 'closing_time') && str_contains($msg, 'required')) {
        return 'api.error_closing_time_required';
    }
    if ((str_contains($msg, 'opening_time') || str_contains($msg, 'closing_time')) && (str_contains($msg, 'format') || str_contains($msg, 'regex'))) {
        return 'api.error_time_format_invalid';
    }
    if (str_contains($msg, 'is_active') && (str_contains($msg, 'boolean') || str_contains($msg, 'true or false'))) {
        return 'api.error_is_active_invalid';
    }
    if (str_contains($msg, 'is_available') && (str_contains($msg, 'boolean') || str_contains($msg, 'true or false'))) {
        return 'api.error_is_available_invalid';
    }

    /* ================= fallback ================= */

    return 'api.error';
}



    
}
