<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\Order;
use App\Models\Product;
use App\Models\Order_Items;
use App\Models\Delivery_Driver;
use App\Models\DeliveryFee;
use App\Models\OwnerProductListing;
use App\Models\OrderLocation;
use Illuminate\Support\Facades\DB;
use App\Services\FirebaseService;
use App\Services\PackService;
use App\Services\PricingEngine;
use App\Services\PromoCodeService;
use Illuminate\Support\Facades\Validator; 




class OrderController extends Controller
{
public function createOrder(Request $request)
{
    $validator = Validator::make($request->all(), [
        'delivery_driver_id' => 'nullable|exists:delivery_drivers,id',
        'products' => 'required_without:packs|array|min:1',
        'products.*.product_id' => 'required|exists:products,id',
        'products.*.business_owner_id' => 'nullable|exists:business_owners,id',
        'products.*.quantity' => 'required|integer|min:1',
        'products.*.extras' => 'nullable|array',
        'products.*.extras.*.product_id' => 'required_with:products.*.extras|exists:products,id',
        'products.*.extras.*.quantity' => 'nullable|integer|min:1',
        'packs' => 'required_without:products|array|min:1',
        'packs.*.pack_id' => 'required|exists:packs,id',
        'packs.*.business_owner_id' => 'required|exists:business_owners,id',
        'packs.*.quantity' => 'nullable|integer|min:1',
        'promo_code' => 'nullable|string',
        'address' => 'nullable|string',
        'location_name' => 'nullable|string',
        'latitude' => 'nullable|numeric',
        'longitude' => 'nullable|numeric',
        'notes' => 'nullable|string',
        'building_name' => 'nullable|string',
        'floor' => 'nullable|string',
        'location_notes' => 'nullable|string',
    ]);

    if ($validator->fails()) {
        $firstError = strtolower($validator->errors()->first());
        $errorKey = $this->convertToErrorKey($firstError);

        return response()->json([
            'success' => false,
            'error_key' => $errorKey,
        ], 422);
    }

    DB::beginTransaction();

    try {
        $user = auth()->user();
        $pricingEngine = new PricingEngine();
        $packService = new PackService();
        $promoCodeService = new PromoCodeService();

        if (!$user || $user->number_phone_verified_at === null || $user->status !== 'approved') {
            return response()->json([
                'error_key' => 'api.please_verify_phone_before_ordering'
            ], 403);
        }

        $orderLocation = OrderLocation::create([
            'location_name' => $request->location_name ?? 'Unknown Location',
            'address' => $request->address ?? 'Unknown Address',
            'latitude' => $request->latitude,
            'longitude' => $request->longitude,
            'building_name' => $request->building_name,
            'floor' => $request->floor,
            'location_notes' => $request->location_notes,
        ]);

        $order = Order::create([
            'client_id' => $user->client->id,
            'delivery_driver_id' => $request->delivery_driver_id ?? null,
            'status' => 'pending',
            'order_location_id' => $orderLocation->id,
            'additional_notes' => $request->notes ?? null,
            'total_price' => 0,
        ]);

        $orderNumber = date('Ym') . str_pad($order->id, 5, '0', STR_PAD_LEFT);
        $order->update(['order_id' => $orderNumber]);

        $subtotal = 0.0;
        $itemDiscountTotal = 0.0;
        $promoDiscount = 0.0;
        $savedOrderItems = [];
        $total_shops_in_order = [];
        $appliedOfferIds = [];
        $promoCodeModel = null;

        // ── Products ──────────────────────────────────────────────────────────
        foreach (($request->products ?? []) as $p) {
            $result             = $this->processProductItem($p, $order, $pricingEngine);
            $savedOrderItems[]  = $result['saved_item'];
            $subtotal          += $result['subtotal_delta'];
            $itemDiscountTotal += $result['discount_delta'];
            foreach ($result['applied_offer_ids'] as $oid) { $appliedOfferIds[$oid] = true; }
            if ($result['shop_id']) { $total_shops_in_order[$result['shop_id']] = true; }
        }

        // ── Packs ─────────────────────────────────────────────────────────────
        foreach (($request->packs ?? []) as $packInput) {
            $result             = $this->processPackItem($packInput, $order, $packService, $pricingEngine);
            $savedOrderItems[]  = $result['saved_item'];
            $subtotal          += $result['subtotal_delta'];
            $itemDiscountTotal += $result['discount_delta'];
            foreach ($result['applied_offer_ids'] as $oid) { $appliedOfferIds[$oid] = true; }
            $total_shops_in_order[$result['shop_id']] = true;
        }

        $shopsCount = count($total_shops_in_order);

        // Load fees from DB instead of hardcoded values.
        $fees = DeliveryFee::first();

        $baseDeliveryFee = (float)($fees->base_delivery_fee ?? 0);
        $additionalShopFee = (float)($fees->additional_shop_fee ?? 0);
        $serviceFee = (float)($fees->service_fee ?? 0);

        // If shop IDs were not provided in payload, treat order as single-shop.
        if ($shopsCount === 0 && !empty($request->products)) {
            $shopsCount = 1;
        }

        $baseOrderPrice = 0;
        if ($shopsCount >= 1) {
            $baseOrderPrice = $baseDeliveryFee + $serviceFee;

            if ($shopsCount > 1) {
                $baseOrderPrice += ($shopsCount - 1) * $additionalShopFee;
            }
        }

        if (!empty($request->promo_code)) {
            $promoValidation = $promoCodeService->validateAndResolve(
                $request->promo_code,
                $user,
                max(0, $subtotal - $itemDiscountTotal),
                array_keys($total_shops_in_order)
            );

            if (!$promoValidation['valid']) {
                DB::rollBack();
                return response()->json([
                    'error_key' => 'api.invalid_promo_code',
                    'message' => $promoValidation['message'],
                ], 422);
            }

            $promoCodeModel = $promoValidation['promo_code'];
            $promoDiscount = $promoCodeService->calculateDiscount($promoCodeModel, max(0, $subtotal - $itemDiscountTotal));
        }

        $discountAmount = $itemDiscountTotal + $promoDiscount;
        $total = max(0, $subtotal - $discountAmount + $baseOrderPrice);

        $order->update([
            'subtotal_price' => round($subtotal, 2),
            'discount_amount' => round($discountAmount, 2),
            'delivery_fee' => round(($baseOrderPrice - $serviceFee), 2),
            'service_fee' => round($serviceFee, 2),
            'total_price' => round($total, 2),
            'pricing_meta' => [
                'shops_count' => $shopsCount,
                'item_offer_discount' => round($itemDiscountTotal, 2),
                'promo_discount' => round($promoDiscount, 2),
                'promo_code' => $promoCodeModel?->code,
                'applied_offer_ids' => array_values(array_keys($appliedOfferIds)),
            ],
        ]);

        if ($promoCodeModel && $promoDiscount > 0) {
            $promoCodeService->markRedeemed($promoCodeModel, $user, $order->id, $promoDiscount);
        }

        DB::commit();

        $order->load([
            'items.product.category',
            'items.businessOwner',
            'items.appliedOffer.targets',
            'location',
        ]);
        $formattedItems = $this->formatOrderItems($order->items);

        $responseData = [
            'id' => $order->id,
            'order_id' => $order->order_id,
            'client_id' => $order->client_id,
            'delivery_driver_id' => $order->delivery_driver_id,
            'delivery_driver_name' => $order->deliveryDriver->user->name ?? 'N/A',
            'status' => $order->status,
            'address' => $order->location ? $order->location->address : null,
            'location_name'=> $order->location ? $order->location->location_name : null,
            'building_name' => $order->location ? $order->location->building_name : null,
            'floor' => $order->location ? $order->location->floor : null,
            'location_notes' => $order->location ? $order->location->location_notes : null,
            'total_price' => (float)$order->total_price,
            'created_at' => $order->created_at,
            'updated_at' => $order->updated_at,
            'items' => $formattedItems,
            'item_count' => count($formattedItems),
            'notes' => $order->additional_notes,
            'pricing' => [
                'subtotal_price' => (float)$order->subtotal_price,
                'discount_amount' => (float)$order->discount_amount,
                'delivery_fee' => (float)$order->delivery_fee,
                'service_fee' => (float)$order->service_fee,
                'total_price' => (float)$order->total_price,
                'promo_code' => $promoCodeModel?->code,
            ],
        ];

    } catch (\Exception $e) {
        DB::rollBack();
        $msg = $e->getMessage();
        // Business logic errors thrown by helper methods carry an api.* key
        if (str_starts_with($msg, 'api.')) {
            return response()->json(['error_key' => $msg], 400);
        }
        return response()->json([
            'error_key' => 'api.order_creation_failed',
            'error'     => $msg,
        ], 500);
    }

    try {
        $firebase = new \App\Services\FirebaseService();
        $client = \App\Models\Client::with('user')->find($order->client_id);

        $firebaseItems = $formattedItems ?? $this->formatOrderItems($order->items);

        $title = "طلب جديد";

        if ($request->delivery_driver_id) {
            $body = "لديك طلب جديد من " . ($client?->user?->name ?? 'عميل') . " موجه لك خصيصاً.";
        } else {
            $body = "لديك طلب جديد من " . ($client?->user?->name ?? 'عميل');
        }

        $data = [
            'id'=> $order->id,
            'order_id' => (string)$order->order_id,
            'order_number' => $order->order_id,
            'delivery_driver_id' => $order->delivery_driver_id ? (string)$order->delivery_driver_id : '',
            'client_id' => (string)$order->client_id,
            'client_name' => $client?->user?->name ?? 'Customer',
            'number_phone' => $client?->user?->number_phone ?? '',
            'client_phone' => $client?->user?->number_phone ?? '',
            'status' => 'pending',
            'total_price' => (string)$order->total_price,
            'address' => $order->location ? ($order->location->address ?? '') : '',
            'location_name'=> $order->location ? ($order->location->location_name ?? '') : '',
            'latitude' => $order->location ? ($order->location->latitude ?? '') : '',
            'longitude' => $order->location ? ($order->location->longitude ?? '') : '',
            'building_name' => $order->location ? ($order->location->building_name ?? '') : '',
            'floor' => $order->location ? ($order->location->floor ?? '') : '',
            'location_notes' => $order->location ? ($order->location->location_notes ?? '') : '',
            'created_at' => $order->created_at?->toISOString(),
            'updated_at' => $order->updated_at?->toISOString(),
            'additional_notes' => $order->additional_notes ?? '',
            'notes' => $order->additional_notes ?? '',
            'screen' => 'delivery',
            'type' => 'new_order',
            'click_action' => 'FLUTTER_NOTIFICATION_CLICK',
            'channel_id' => 'orders',
            'badge' => '1',
            'promo_code' => $order->pricing_meta['promo_code'] ?? '',
            'pricing' => json_encode([
                'subtotal_price' => (float) ($order->subtotal_price ?? 0),
                'discount_amount' => (float) ($order->discount_amount ?? 0),
                'delivery_fee' => (float) ($order->delivery_fee ?? 0),
                'service_fee' => (float) ($order->service_fee ?? 0),
                'total_price' => (float) $order->total_price,
                'promo_code' => $order->pricing_meta['promo_code'] ?? null,
            ]),
            'item_count' => (string) count($firebaseItems),
            'items' => json_encode($firebaseItems),
        ];

        if ($request->delivery_driver_id) {
            $driver = \App\Models\Delivery_Driver::find($request->delivery_driver_id);
            if ($driver && $driver->fcm_token) {
                $firebase->sendNotification($driver->fcm_token, $title, $body, $data);
            }
        } else {
            $tokens = \App\Models\Delivery_Driver::where('is_active', true)
                ->whereNotNull('fcm_token')
                ->pluck('fcm_token')
                ->toArray();

            if (count($tokens) > 0) {
                $firebase->sendNotificationToMultiple($tokens, $title, $body, $data);
            }
        }

    } catch (\Exception $e) {
    }

    return response()->json([
        'message_key' => "api.order_created_successfully",
        'order' => $responseData
    ], 201);
}


// public function showOrder($id)
// {
//     $order = Order::with('items.product.category', 'items.product.businessOwners')->findOrFail($id);

//     return response()->json($order);
// }

// ─── Private helpers for createOrder ─────────────────────────────────────────

/**
 * Process one product (+ its extras). Throws \Exception('api.*') on business errors.
 * Returns: saved_item, subtotal_delta, discount_delta, applied_offer_ids, shop_id
 */
private function processProductItem(array $p, Order $order, PricingEngine $pricingEngine): array
{
    $product       = Product::findOrFail($p['product_id']);
    $businessOwner = null;
    $listing       = null;

    if (!empty($p['business_owner_id'])) {
        $businessOwner = $product->businessOwners()
            ->where('business_owner_id', $p['business_owner_id'])
            ->first();

        if (!$businessOwner)                                                                { throw new \Exception('api.owner_not_linked_to_product'); }
        if (method_exists($businessOwner, 'isOpenNow') && !$businessOwner->isOpenNow())    { throw new \Exception('api.error_store_closed_cannot_order'); }
        if (!$businessOwner->is_available)                                                  { throw new \Exception('api.error_store_unavailable_cannot_order'); }

        $listing = OwnerProductListing::query()
            ->where('business_owner_id', $businessOwner->id)
            ->where('product_id', $product->id)
            ->where('is_active', true)
            ->first();
    }

    $baseUnitPrice  = (float)($listing?->base_price ?? $product->price);
    $baseLineTotal  = $baseUnitPrice * $p['quantity'];
    $offerResult    = $pricingEngine->applyBestItemOffer($baseLineTotal, [
        'listing_id'        => $listing?->id,
        'category_id'       => $product->category_id,
        'business_owner_id' => $businessOwner?->id,
    ]);
    $lineDiscount   = (float)$offerResult['discount'];
    $finalLineTotal = (float)$offerResult['final_line_total'];
    $finalUnitPrice = $p['quantity'] > 0 ? $finalLineTotal / $p['quantity'] : $baseUnitPrice;

    $mainItem = Order_Items::create([
        'order_id'                 => $order->id,
        'product_id'               => $product->id,
        'business_owner_id'        => $businessOwner?->id ?? null,
        'owner_product_listing_id' => $listing?->id,
        'source_type'              => 'product',
        'source_id'                => $product->id,
        'quantity'                 => $p['quantity'],
        'price'                    => $finalUnitPrice,
        'base_unit_price'          => $baseUnitPrice,
        'final_unit_price'         => $finalUnitPrice,
        'line_discount_amount'     => $lineDiscount,
        'applied_offer_id'         => $offerResult['offer_id'],
        'is_main'                  => true,
        'parent_item_id'           => null,
    ]);

    $offerIds  = !empty($offerResult['offer_id']) ? [(int)$offerResult['offer_id']] : [];
    $savedItem = [
        'order_item_id'      => $mainItem->id,
        'product_id'         => $product->id,
        'product_name'       => $product->name,
        'product_image'      => $product->image ?? '',
        'business_name'      => $businessOwner?->business_name ?? ($product->businessOwners()->first()?->business_name ?? 'N/A'),
        'latitude'           => $businessOwner?->latitude  ?? ($product->businessOwners()->first()?->latitude  ?? null),
        'longitude'          => $businessOwner?->longitude ?? ($product->businessOwners()->first()?->longitude ?? null),
        'business_owner_id'  => $businessOwner?->id        ?? ($product->businessOwners()->first()?->id        ?? null),
        'quantity'           => (int)$mainItem->quantity,
        'base_unit_price'    => (float)$baseUnitPrice,
        'price'              => (float)$finalLineTotal,
        'line_discount'      => (float)$lineDiscount,
        'offer_target_type'  => $offerResult['offer_target_type'] ?? null,
        'offer_target_name'  => $offerResult['offer_target_name'] ?? null,
        'source_type'        => 'product',
        'extras'             => [],
    ];
    $subtotalDelta = $baseLineTotal;
    $discountDelta = $lineDiscount;

    foreach (($p['extras'] ?? []) as $extraRaw) {
        $extra = $this->processExtraItem($extraRaw, $p, $order, $mainItem, $businessOwner, $pricingEngine);
        if ($extra['saved_extra'] !== null) {
            $savedItem['extras'][] = $extra['saved_extra'];
            $subtotalDelta        += $extra['subtotal_delta'];
            $discountDelta        += $extra['discount_delta'];
            if ($extra['offer_id'] !== null) { $offerIds[] = $extra['offer_id']; }
        }
    }

    return [
        'saved_item'        => $savedItem,
        'subtotal_delta'    => $subtotalDelta,
        'discount_delta'    => $discountDelta,
        'applied_offer_ids' => $offerIds,
        'shop_id'           => $businessOwner?->id,
    ];
}

/**
 * Process one extra item attached to a parent product.
 */
private function processExtraItem(
    mixed $extraRaw,
    array $parentInput,
    Order $order,
    Order_Items $parentItem,
    $businessOwner,
    PricingEngine $pricingEngine
): array {
    $extraProductId = is_array($extraRaw) ? ($extraRaw['product_id'] ?? null) : $extraRaw;
    $extraQty       = is_array($extraRaw) ? (int)($extraRaw['quantity'] ?? 1) : 1;

    if (!$extraProductId) {
        return ['saved_extra' => null, 'subtotal_delta' => 0.0, 'discount_delta' => 0.0, 'offer_id' => null];
    }

    $extraProduct = Product::findOrFail($extraProductId);
    $extraListing = null;

    if (!empty($parentInput['business_owner_id'])) {
        $extraOwner = $extraProduct->businessOwners()
            ->where('business_owner_id', $parentInput['business_owner_id'])
            ->first();

        if (!$extraOwner)                                                               { throw new \Exception('api.owner_not_linked_to_product'); }
        if (method_exists($extraOwner, 'isOpenNow') && !$extraOwner->isOpenNow())      { throw new \Exception('api.store_closed_cannot_order'); }
        if (!$extraOwner->is_available)                                                 { throw new \Exception('api.error_store_unavailable_cannot_order'); }

        $extraListing = OwnerProductListing::query()
            ->where('business_owner_id', $extraOwner->id)
            ->where('product_id', $extraProduct->id)
            ->where('is_active', true)
            ->first();
    }

    $extraBaseUnitPrice  = (float)($extraListing?->base_price ?? $extraProduct->price);
    $extraBaseLineTotal  = $extraBaseUnitPrice * $extraQty;
    $extraOfferResult    = $pricingEngine->applyBestItemOffer($extraBaseLineTotal, [
        'listing_id'        => $extraListing?->id,
        'category_id'       => $extraProduct->category_id,
        'business_owner_id' => $businessOwner?->id,
    ]);
    $extraLineDiscount   = (float)$extraOfferResult['discount'];
    $extraFinalLineTotal = (float)$extraOfferResult['final_line_total'];
    $extraFinalUnitPrice = $extraQty > 0 ? $extraFinalLineTotal / $extraQty : $extraBaseUnitPrice;

    $extraItem = Order_Items::create([
        'order_id'                 => $order->id,
        'product_id'               => $extraProduct->id,
        'business_owner_id'        => $businessOwner?->id ?? null,
        'owner_product_listing_id' => $extraListing?->id,
        'source_type'              => 'product',
        'source_id'                => $extraProduct->id,
        'quantity'                 => $extraQty,
        'price'                    => $extraFinalUnitPrice,
        'base_unit_price'          => $extraBaseUnitPrice,
        'final_unit_price'         => $extraFinalUnitPrice,
        'line_discount_amount'     => $extraLineDiscount,
        'applied_offer_id'         => $extraOfferResult['offer_id'],
        'is_main'                  => false,
        'parent_item_id'           => $parentItem->id,
    ]);

    return [
        'saved_extra' => [
            'order_item_id'  => $extraItem->id,
            'product_id'     => $extraProduct->id,
            'product_name'   => $extraProduct->name,
            'product_image'  => $extraProduct->image ?? '',
            'quantity'       => (int)$extraItem->quantity,
            'base_unit_price'=> (float)$extraBaseUnitPrice,
            'price'          => (float)$extraFinalLineTotal,
            'line_discount'  => (float)$extraLineDiscount,
        ],
        'subtotal_delta' => $extraBaseLineTotal,
        'discount_delta' => $extraLineDiscount,
        'offer_id'       => !empty($extraOfferResult['offer_id']) ? (int)$extraOfferResult['offer_id'] : null,
    ];
}

/**
 * Process one pack.
 * PRICING FIX: subtotal = pack_price × qty — NOT the sum of individual component snapshot prices.
 */
private function processPackItem(
    array $packInput,
    Order $order,
    PackService $packService,
    PricingEngine $pricingEngine
): array {
    $pack = $packService->getValidatedPack((int)$packInput['pack_id'], (int)$packInput['business_owner_id']);

    if (!$pack)                                                                                  { throw new \Exception('api.pack_not_available'); }
    if (method_exists($pack->businessOwner, 'isOpenNow') && !$pack->businessOwner->isOpenNow()) { throw new \Exception('api.error_store_closed_cannot_order'); }
    if (!$pack->businessOwner->is_available)                                                     { throw new \Exception('api.error_store_unavailable_cannot_order'); }

    $packQuantity = (int)($packInput['quantity'] ?? 1);
    $packLines    = $packService->explodePackLines($pack, $packQuantity);

    // Pack price is fixed — use pack_price, NOT the sum of individual component snapshot prices
    $packBaseTotal   = (float)$pack->pack_price * $packQuantity;
    $packOfferResult = $pricingEngine->applyBestItemOffer($packBaseTotal, [
        'business_owner_id' => $pack->business_owner_id,
    ]);
    $packDiscount = (float)$packOfferResult['discount'];

    $savedItem = [
        'source_type'       => 'pack',
        'pack_id'           => $pack->id,
        'pack_name'         => $pack->name,
        'pack_image'        => $pack->image ?? '',
        'pack_price'        => (float)$pack->pack_price,
        'business_owner_id' => $pack->business_owner_id,
        'business_name'     => $pack->businessOwner->business_name,
        'quantity'          => $packQuantity,
        'pack_total_price'  => (float)$pack->pack_price * $packQuantity,
        'items'             => [],
    ];

    // Store ONE order_items row for the pack itself
    $packRow = Order_Items::create([
        'order_id'                 => $order->id,
        'product_id'               => null,
        'business_owner_id'        => $pack->business_owner_id,
        'owner_product_listing_id' => null,
        'source_type'              => 'pack',
        'source_id'                => $pack->id,
        'quantity'                 => $packQuantity,
        'price'                    => (float)$pack->pack_price,
        'base_unit_price'          => (float)$pack->pack_price,
        'final_unit_price'         => (float)$pack->pack_price,
        'line_discount_amount'     => 0,
        'applied_offer_id'         => !empty($packOfferResult['offer_id']) ? (int)$packOfferResult['offer_id'] : null,
        'is_main'                  => true,
        'parent_item_id'           => null,
    ]);

    // Build response items from pack definition (no extra DB rows needed)
    foreach ($packLines as $line) {
        $product = Product::find($line['product_id']);
        $savedItem['items'][] = [
            'order_item_id'  => $packRow->id,
            'product_id'     => $line['product_id'],
            'product_name'   => $product?->name ?? 'N/A',
            'product_image'  => $product?->image ?? '',
            'unit_price'     => (float)$line['unit_price'],
            'base_unit_price'=> (float)$line['unit_price'],
            'price'          => (float)$line['unit_price'],
            'from_pack'      => true,
        ];
    }

    return [
        'saved_item'        => $savedItem,
        'subtotal_delta'    => $packBaseTotal,
        'discount_delta'    => $packDiscount,
        'applied_offer_ids' => !empty($packOfferResult['offer_id']) ? [(int)$packOfferResult['offer_id']] : [],
        'shop_id'           => $pack->business_owner_id,
    ];
}

public function clientOrders()
{
    try {
        $user = auth()->user();
        
        if (!$user || !$user->client) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_a_client',
            ], 403);
        }

        $clientId = $user->client->id;

        $orders = Order::where('client_id', $clientId)
            ->with('items.product', 'items.businessOwner', 'deliveryDriver.user', 'location')
            ->orderBy('created_at', 'desc')
            ->get();

        return response()->json([
            'success' => true,
            'message_key' => 'api.success_orders_fetched',
            'data' => $this->buildClientOrdersResponse($orders)
        ]);

    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.orders_fetch_failed',
            'params' => ['exception' => $e->getMessage()]
        ], 500);
    }
}

public function clientActiveOrders()
{
    try {
        $user = auth()->user();

        if (!$user || !$user->client) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.not_a_client',
            ], 403);
        }

        $clientId = $user->client->id;

        $orders = Order::where('client_id', $clientId)
            ->whereIn('status', ['pending', 'accepted'])
            ->with('items.product', 'items.businessOwner', 'deliveryDriver.user', 'location')
            ->orderBy('created_at', 'desc')
            ->get();

        return response()->json([
            'success' => true,
            'message_key' => 'api.success_orders_fetched',
            'data' => $this->buildClientOrdersResponse($orders)
        ]);

    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.orders_fetch_failed',
            'params' => ['exception' => $e->getMessage()]
        ], 500);
    }
}

private function buildClientOrdersResponse($orders)
{
    return $orders->map(function ($order) {
        $items = $this->formatOrderItems($order->items);

        return [
            'id' => $order->id,
            'order_id' => $order->order_id,
            'client_id' => $order->client_id,
            'delivery_driver_id' => $order->delivery_driver_id,
            'status' => $order->status,
            'total_price' => (float)$order->total_price,
            'address' => $order->location ? $order->location->address : null,
            'location_name' => $order->location ? $order->location->location_name : null,
            'latitude' => $order->location ? $order->location->latitude : null,
            'longitude' => $order->location ? $order->location->longitude : null,
            'building_name' => $order->location ? $order->location->building_name : null,
            'floor' => $order->location ? $order->location->floor : null,
            'location_notes' => $order->location ? $order->location->location_notes : null,
            'accepted_date' => $order->accepted_date,
            'created_at' => $order->created_at,
            'updated_at' => $order->updated_at,
            'delivery_driver' => $order->deliveryDriver ? [
                'id' => $order->deliveryDriver->id,
                'user_id' => $order->deliveryDriver->user->id,
                'number_phone' => $order->deliveryDriver->user->number_phone,
                'name' => $order->deliveryDriver->user->name ?? 'N/A',
                'is_active' => $order->deliveryDriver->is_active,
                'avatar' => $order->deliveryDriver->avatar,
            ] : null,
            'pricing' => [
                'subtotal_price' => (float) ($order->subtotal_price ?? 0),
                'discount_amount' => (float) ($order->discount_amount ?? 0),
                'delivery_fee' => (float) ($order->delivery_fee ?? 0),
                'service_fee' => (float) ($order->service_fee ?? 0),
                'total_price' => (float) $order->total_price,
                'promo_code' => $order->pricing_meta['promo_code'] ?? null,
            ],
            'items' => $items,
            'item_count' => count($items),
            'notes' => $order->additional_notes ?? '',
        ];
    });
}







    private function convertToErrorKey(string $message): string
{
    $msg = strtolower($message);

    /* ================= Validation errors ================= */

    // Required fields
    if (str_contains($msg, 'required')) {
        if (str_contains($msg, 'delivery_driver_id')) return 'api.delivery_driver_id_required';
        if (str_contains($msg, 'products')) return 'api.products_array_required';
        if (str_contains($msg, 'product_id')) return 'api.product_id_required';
        if (str_contains($msg, 'quantity')) return 'api.quantity_required';
        if (str_contains($msg, 'extras')) return 'api.extras_array_invalid';
        if (str_contains($msg, 'address')) return 'api.address_invalid';
    }

    // Array validation
    if (str_contains($msg, 'array')) {
        if (str_contains($msg, 'products')) return 'api.products_must_be_array';
        if (str_contains($msg, 'extras')) return 'api.extras_must_be_array';
    }

    // Minimum validation
    if (str_contains($msg, 'min')) {
        if (str_contains($msg, 'products')) return 'api.products_array_min';
        if (str_contains($msg, 'quantity')) return 'api.quantity_min';
        if (str_contains($msg, 'extras.quantity')) return 'api.extras_quantity_min';
    }

    // Exists validation
    if (str_contains($msg, 'exists')) {
        if (str_contains($msg, 'delivery_driver_id')) return 'api.delivery_driver_id_invalid';
        if (str_contains($msg, 'product_id')) return 'api.product_id_invalid';
        if (str_contains($msg, 'business_owner_id')) return 'api.business_owner_id_invalid';
        if (str_contains($msg, 'extras.product_id')) return 'api.extras_product_id_invalid';
    }

    // Integer validation
    if (str_contains($msg, 'integer')) {
        if (str_contains($msg, 'quantity')) return 'api.quantity_must_be_integer';
        if (str_contains($msg, 'extras.quantity')) return 'api.extras_quantity_must_be_integer';
    }

    // String validation
    if (str_contains($msg, 'string')) {
        if (str_contains($msg, 'address')) return 'api.address_must_be_string';
    }

    // Nullable validation (for optional fields)
    if (str_contains($msg, 'nullable')) {
        if (str_contains($msg, 'delivery_driver_id')) return 'api.delivery_driver_id_optional';
        if (str_contains($msg, 'extras')) return 'api.extras_optional';
        if (str_contains($msg, 'address')) return 'api.address_optional';
        if (str_contains($msg, 'business_owner_id')) return 'api.business_owner_id_optional';
    }

    // Required with validation (extras.product_id)
    if (str_contains($msg, 'required_with')) {
        if (str_contains($msg, 'extras.product_id')) return 'api.extras_product_id_required_with_extras';
    }

    /* ================= Business logic errors ================= */
    if (str_contains($msg, 'please_verify_phone_before_ordering')) return 'api.please_verify_phone_before_ordering';
    if (str_contains($msg, 'owner_not_linked_to_product')) return 'api.owner_not_linked_to_product';
    if (str_contains($msg, 'store_closed_cannot_order')) return 'api.store_closed_cannot_order';
    if (str_contains($msg, 'order_creation_failed')) return 'api.order_creation_failed';
    if (str_contains($msg, 'order_created_successfully')) return 'api.order_created_successfully';

    // Additional validation errors that might come from Laravel
    if (str_contains($msg, 'invalid')) return 'api.invalid_input';
    if (str_contains($msg, 'format')) return 'api.invalid_format';
    if (str_contains($msg, 'must be')) return 'api.invalid_type';

    /* ================= Fallback ================= */
    return 'api.validation_error';
}



}