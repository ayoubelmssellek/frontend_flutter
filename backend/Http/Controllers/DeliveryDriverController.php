<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use App\Models\Order;
use App\Models\Delivery_Driver;
use App\Models\DeliveryFee;
use Carbon\Carbon;
use App\Services\FirebaseService;

class DeliveryDriverController extends Controller
{
public function toggleStatus($id)
{
    try {
        $driver = Delivery_Driver::where('user_id', $id)->firstOrFail();
        $driver->is_active = !$driver->is_active;
        $driver->save();

        return response()->json([
            'success' => true,
            'message_key' => 'api.status_toggled',
            'data' => [
                'driver_id' => $driver->id,
                'is_active' => $driver->is_active,
            ]
        ]);

    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.not_found',
        ], 404);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.status_toggle_failed',
        ], 500);
    }
}


public function pendingOrders()
{
    $user = auth()->user();
    $driver_id = $user->deliveryDriver?->id; // حماية من null

    try {
        $orders = Order::where('status', 'pending')
            ->where('created_at', '>=', Carbon::now()->subHours(24)) // آخر 24 ساعة
            ->where(function ($query) use ($driver_id) {
                if ($driver_id) {
                    // الطلبات الغير معينة + الطلبات الخاصة بالسائق الحالي
                    $query->whereNull('delivery_driver_id')
                          ->orWhere('delivery_driver_id', $driver_id);
                } else {
                    // إذا المستخدم ما عندوش سائق مربوط، نرجعو غير الطلبات العامة
                    $query->whereNull('delivery_driver_id');
                }
            })
            ->with(['client.user', 'items.product', 'items.product.businessOwners', 'items.businessOwner', 'location'])
            ->orderBy('created_at', 'desc')
            ->get()
            ->map(function ($order) {
                $items = $this->formatOrderItems($order->items);
                return [
                    'id' => $order->id,
                    'order_id' => $order->order_id,
                    'delivery_driver_id' => $order->delivery_driver_id,
                    'client_id' => $order->client_id,
                    'client_name' => $order->client?->user?->name ?? 'N/A',
                    'number_phone' => $order->client?->user?->number_phone ?? 'N/A',
                    'status' => $order->status,
                    'total_price' => (float)$order->total_price,
                    'address' => $order->location ? $order->location->address : null,
                    'location_name' => $order->location ? $order->location->location_name : null,
                    'floor' => $order->location ? $order->location->floor : null,
                    'building_name' => $order->location ? $order->location->building_name : null,
                    'location_notes' => $order->location ? $order->location->location_notes : null,
                    'latitude' => $order->location ? $order->location->latitude : null,
                    'longitude' => $order->location ? $order->location->longitude : null,
                    'created_at' => $order->created_at,
                    'updated_at' => $order->updated_at,
                    'pricing' => $this->buildPricingPayload($order),
                    'items' => $items,
                    'item_count' => count($items),
                    'additional_notes' => $order->additional_notes ?? '',
                    'notes' => $order->additional_notes ?? '',
                ];
            });

        return response()->json([
            'success' => true,
            'message_key' => 'api.pending_orders_fetched',
            'data' => $orders
        ]);

    } catch (\Exception $e) {
        Log::error('delivery_driver.pending_orders_failed', [
            'driver_user_id' => $user?->id,
            'driver_id' => $driver_id,
            'message' => $e->getMessage(),
            'file' => $e->getFile(),
            'line' => $e->getLine(),
            'trace' => $e->getTraceAsString(),
        ]);

        $response = [
            'success' => false,
            'error_key' => 'api.pending_orders_failed',
        ];

        if (config('app.debug')) {
            $response['error'] = $e->getMessage();
            $response['at'] = $e->getFile() . ':' . $e->getLine();
        }

        return response()->json([
            ...$response
        ], 500);
    }
}





public function acceptOrder(Request $request, $orderId)
{
    try {
        $driver = auth()->user()->deliveryDriver;

        if (!$driver) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_delivery_driver',
            ], 400);
        }

        DB::beginTransaction();

        $order = Order::where('id', $orderId)->lockForUpdate()->firstOrFail();

        if (
            $order->status !== 'pending' ||
            ($order->delivery_driver_id !== null && $order->delivery_driver_id != $driver->id)
        ) {
            DB::rollBack();

            return response()->json([
                'success' => false,
                'error_key' => 'api.already_accepted',
            ], 409);
        }

        $order->delivery_driver_id = $driver->id;
        $order->status = 'accepted';
        $order->accepted_date = now();
        $order->save();

        DB::commit();

        $this->notifyOrderAccepted($driver->id, $order->id);

        return response()->json([
            'success' => true,
            'message_key' => 'api.order_accepted',
            'data' => $order,
        ]);
    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        DB::rollBack();

        return response()->json([
            'success' => false,
            'error_key' => 'api.not_found',
        ], 404);
    } catch (\Exception $e) {
        DB::rollBack();

        \Log::error('Accept order failed: ' . $e->getMessage());

        return response()->json([
            'success' => false,
            'error_key' => 'api.accept_failed',
        ], 500);
    }
}



private function notifyOrderAccepted($acceptedByDriverId, $orderId)
{
    $firebase = new FirebaseService();

    // Main real-time method: Flutter listens to delivery_order_events/{orderId}
    try {
        $firebase->publishDeliveryOrderAcceptedEvent(
            (int) $orderId,
            (int) $acceptedByDriverId
        );
    } catch (\Exception $e) {
        \Log::error('RTDB order accepted notify failed: ' . $e->getMessage());
    }
}
public function deliverOrder($orderId)
{
    try {
        $driver = auth()->user()->deliveryDriver;

        if (!$driver) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_delivery_driver'
            ], 400);
        }

        // Accept both internal DB id and public order_id to avoid mismatched identifiers from clients.
        $order = Order::where(function ($query) use ($orderId) {
                $query->where('id', $orderId)
                      ->orWhere('order_id', $orderId);
            })
            ->firstOrFail();

        if ((int) $order->delivery_driver_id !== (int) $driver->id) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_found'
            ], 404);
        }

        // Idempotent response: if already delivered, return success instead of failing on retries.
        if ($order->status === 'delivered') {
            return response()->json([
                'success' => true,
                'message_key' => 'api.order_delivered',
                'data' => $order
            ]);
        }

        if ($order->status != 'accepted') {
            return response()->json([
                'success' => false,
                'error_key' => 'api.cannot_deliver_before_accept'
            ], 400);
        }

        // تحديث حالة الطلب
        $order->status = 'delivered';
        $order->save();

        return response()->json([
            'success' => true,
            'message_key' => 'api.order_delivered',
            'data' => $order
        ]);

    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.not_found'
        ], 404);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.deliver_failed'
        ], 500);
    }
}
    
public function getDriverOrders()
{
    try {
        $user = auth()->user();

        // تحقق أن المستخدم فعلاً سائق
        if (!$user || !$user->deliveryDriver) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_driver'
            ], 403);
        }

        $driver = $user->deliveryDriver;

        $orders = Order::where('delivery_driver_id', $driver->id)
            ->with(['client.user', 'items.product', 'items.product.businessOwners', 'items.businessOwner', 'location'])
            ->whereIn('status', ['accepted', 'delivered','cancelled'])
            ->orderBy('accepted_date', 'desc')
            ->get()
            ->map(function ($order) {
                $items = $this->formatOrderItems($order->items);
                return [
                    'id' => $order->id,
                    'order_id' => $order->order_id,
                       'delivery_driver_id' => $order->delivery_driver_id,
                    'client_id' => $order->client_id,
                    'client_name' => $order->client?->user?->name ?? 'N/A',
                    'number_phone' => $order->client?->user?->number_phone ?? 'N/A',
                    'status' => $order->status,
                    'total_price' => (float)$order->total_price,
                    'location_name' => $order->location ? $order->location->location_name : null,
                    'floor' => $order->location ? $order->location->floor : null,
                    'building_name' => $order->location ? $order->location->building_name : null,
                    'location_notes' => $order->location ? $order->location->location_notes : null,
                    'address' => $order->location ? $order->location->address : null,
                    'latitude' => $order->location ? $order->location->latitude : null,
                    'longitude' => $order->location ? $order->location->longitude : null,
                    'created_at' => $order->created_at,
                       'updated_at' => $order->updated_at,
                    'accepted_date' => $order->accepted_date,
                    'pricing' => $this->buildPricingPayload($order),
                    'items' => $items,
                    'item_count' => count($items),
                    'notes' => $order->additional_notes ?? '',
                ];
            });

        return response()->json([
            'success' => true,
            'orders' => $orders
        ]);

    } catch (\Exception $e) {
        Log::error('delivery_driver.fetch_orders_failed', [
            'driver_user_id' => auth()->id(),
            'message' => $e->getMessage(),
            'file' => $e->getFile(),
            'line' => $e->getLine(),
            'trace' => $e->getTraceAsString(),
        ]);

        $response = [
            'success' => false,
            'error_key' => 'api.fetch_orders_failed',
        ];

        if (config('app.debug')) {
            $response['error'] = $e->getMessage();
            $response['at'] = $e->getFile() . ':' . $e->getLine();
        }

        return response()->json([
            ...$response
        ], 500);
    }
}

private function buildPricingPayload(Order $order): array
{
    $storedSubtotal = (float) ($order->subtotal_price ?? 0);
    $storedDiscount = (float) ($order->discount_amount ?? 0);
    $storedDelivery = (float) ($order->delivery_fee ?? 0);
    $storedService  = (float) ($order->service_fee ?? 0);

    // Normal path for newly-created orders where pricing columns are populated.
    if ($storedSubtotal > 0 || $storedDiscount > 0 || $storedDelivery > 0 || $storedService > 0) {
        return [
            'subtotal_price' => $storedSubtotal,
            'discount_amount' => $storedDiscount,
            'delivery_fee' => $storedDelivery,
            'service_fee' => $storedService,
            'total_price' => (float) $order->total_price,
            'promo_code' => data_get($order->pricing_meta, 'promo_code'),
        ];
    }

    // Legacy fallback: reconstruct subtotal/discount from item rows when old records have zero pricing columns.
    $derivedSubtotal = 0.0;
    $derivedDiscount = 0.0;

    foreach ($order->items as $item) {
        $qty = (int) ($item->quantity ?? 0);
        $baseUnit = (float) ($item->base_unit_price ?? $item->price ?? 0);
        $lineDiscount = (float) ($item->line_discount_amount ?? 0);

        $derivedSubtotal += ($baseUnit * $qty);
        $derivedDiscount += $lineDiscount;
    }

    $derivedSubtotal = round($derivedSubtotal, 2);
    $derivedDiscount = round($derivedDiscount, 2);

    $feesTotal = round(max(0, (float) $order->total_price - max(0, $derivedSubtotal - $derivedDiscount)), 2);

    // Best-effort split for legacy orders: use current configured service fee, and keep the remainder as delivery fee.
    $configuredServiceFee = (float) (DeliveryFee::first()?->service_fee ?? 0);
    $estimatedServiceFee = min($configuredServiceFee, $feesTotal);
    $estimatedDeliveryFee = round(max(0, $feesTotal - $estimatedServiceFee), 2);

    return [
        'subtotal_price' => $derivedSubtotal,
        'discount_amount' => $derivedDiscount,
        'delivery_fee' => $estimatedDeliveryFee,
        'service_fee' => $estimatedServiceFee,
        'total_price' => (float) $order->total_price,
        'promo_code' => data_get($order->pricing_meta, 'promo_code'),
        'is_legacy_estimated' => true,
    ];
}


public function updateDriverStatus(Request $request)
{
    try {
        $user = auth()->user();

        if ($user->role_id != 3 || !$user->deliveryDriver) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_delivery_driver'
            ], 403);
        }

        $request->validate([
            'is_active' => 'required|boolean'
        ]);

        $driver = $user->deliveryDriver;
        $driver->is_active = $request->is_active;
        $driver->save();

        return response()->json([
            'success' => true,
            'message_key' => $driver->is_active ? 'api.driver_active' : 'api.driver_inactive',
            'is_active' => $driver->is_active
        ]);

    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.update_status_failed',
            'error' => $e->getMessage()
        ], 500);
    }
}


public function getDriverStatus()
{
    try {
        $user = auth()->user();

        if ($user->role_id != 3 || !$user->deliveryDriver) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_delivery_driver'
            ], 403);
        }

        $driver = $user->deliveryDriver;

        return response()->json([
            'success' => true,
            'is_active' => $driver->is_active,
            'message_key' => 'api.driver_status_fetched'
        ]);

    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.fetch_status_failed',
            'error' => $e->getMessage()
        ], 500);
    }
}


    // get the public info of drivers 
    public function drivers()
    {
        $drivers = Delivery_Driver::with(['orders', 'reviews.client.user', 'user'])
            //->where('id', '!=', 19)
            ->whereHas('user', function ($q) {
                $q->where('status', 'approved');
            })
            ->get()
            ->map(function ($driver) {

                // reviews الصالحة فقط (rating > 0)
                $validReviews = $driver->reviews
                    ->where('rating', '>', 0)
                    ->values();

                $reviewsCount = $validReviews->count();

                if ($reviewsCount > 0) {
                    // إذا كاين reviews صحيحة → نحسب المتوسط منها
                    $finalAvgRating = round($validReviews->avg('rating'), 1);
                } else {
                    // إذا ما كايناش reviews أو كلها 0 → نرجع avg_rating من drivers
                    $finalAvgRating = (float) $driver->avg_rating;
                }

                $ratingBreakdown = collect([5, 4, 3, 2, 1])->map(function ($stars) use ($validReviews, $reviewsCount) {
                    $count = $validReviews->where('rating', $stars)->count();

                    return [
                        'stars' => $stars,
                        'count' => $count,
                        'percentage' => $reviewsCount > 0 ? round(($count / $reviewsCount) * 100, 1) : 0,
                    ];
                })->values();

                $comments = $validReviews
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
                            'created_at' => $review->created_at,
                        ];
                    });

                return [
                    'id' => $driver->id,
                    'name' => $driver->user->name,
                    'avatar'=> $driver->avatar,
                    'status'=> $driver->is_active,
                    'reviews_count' => $reviewsCount,
                    'avg_rating' => $finalAvgRating,
                    'reviews_summary' => [
                        'average_rating' => $finalAvgRating,
                        'total_reviews' => $reviewsCount,
                        'rating_breakdown' => $ratingBreakdown,
                    ],
                    'total_deliveries' => $driver->orders
                        ->where('status', 'delivered')
                        ->where('created_at', '>=', Carbon::now()->startOfMonth())
                        ->count(),
                ];
            })
            ->sortByDesc('avg_rating')
            ->values();



        return response()->json($drivers);
    }

    public function getDriverComments($driverId)
    {
        try {
            $driver = Delivery_Driver::with(['reviews.client.user'])
                ->findOrFail($driverId);

            // All valid reviews (rating > 0) — used for breakdown & avg
            $validReviews = $driver->reviews
                ->where('rating', '>', 0)
                ->values();

            $reviewsCount = $validReviews->count();

            if ($reviewsCount > 0) {
                $finalAvgRating = round($validReviews->avg('rating'), 1);
            } else {
                $finalAvgRating = (float) $driver->avg_rating;
            }

            $ratingBreakdown = collect([5, 4, 3, 2, 1])->map(function ($stars) use ($validReviews, $reviewsCount) {
                $count = $validReviews->where('rating', $stars)->count();

                return [
                    'stars' => $stars,
                    'count' => $count,
                    'percentage' => $reviewsCount > 0 ? round(($count / $reviewsCount) * 100, 1) : 0,
                ];
            })->values();

            // Only reviews that have a written comment
            $comments = $validReviews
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
                        'created_at' => $review->created_at,
                    ];
                });

            return response()->json([
                'success' => true,
                'driver_id' => (int) $driverId,
                'avg_rating' => $finalAvgRating,
                'total_reviews' => $reviewsCount,
                'rating_breakdown' => $ratingBreakdown,
                'comments' => $comments,
                'count' => $comments->count(),
            ]);

        } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_found',
            ], 404);
        } catch (\Exception $e) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.fetch_comments_failed',
            ], 500);
        }
    }

}
