<?php

namespace App\Http\Controllers;

abstract class Controller
{
    /**
     * Shared helper: format order items for API responses.
     * Handles regular products (with extras) and pack items (grouped by pack).
     *
     * NOTE: source_id for pack_item rows stores a PackItem model id,
     * NOT the Pack id — we must load PackItem to resolve the parent Pack.
     */
    protected function formatOrderItems($orderItems): array
    {
        if ($orderItems instanceof \Illuminate\Database\Eloquent\Collection) {
            $orderItems->loadMissing(['appliedOffer.targets', 'product.category']);
        }
        // ----- Product items (main rows + their extras) -----
        $productMainItems = $orderItems->filter(
            fn($i) => ($i->source_type === 'product' || $i->source_type === null) && $i->is_main
        );

        $formatted = $productMainItems->map(function ($item) use ($orderItems) {
            $extras = $orderItems->where('parent_item_id', $item->id)->map(function ($extra) {
                $extraUnitPrice = (float) ($extra->final_unit_price ?? $extra->price);
                return [
                    'order_item_id'        => $extra->id,
                    'product_id'           => $extra->product_id,
                    'product_name'         => $extra->product?->name ?? 'N/A',
                    'product_image'        => $extra->product?->image ?? '',
                    'quantity'             => (int) $extra->quantity,
                    'base_unit_price'      => (float) ($extra->base_unit_price ?? $extraUnitPrice),
                    'final_unit_price'     => $extraUnitPrice,
                    'line_discount_amount' => (float) ($extra->line_discount_amount ?? 0),
                    'price'                => (float) ($extraUnitPrice * $extra->quantity),
                ];
            })->values()->toArray();

            $itemUnitPrice = (float) ($item->final_unit_price ?? $item->price);

            $businessName = 'Unknown Store';
            if ($item->businessOwner) {
                $businessName = $item->businessOwner->business_name ?? 'Unknown Store';
            } elseif ($item->business_owner_id) {
                $business = \App\Models\Business_Owner::find($item->business_owner_id);
                $businessName = $business ? ($business->business_name ?? 'Unknown Store') : 'Unknown Store';
            }

            $offerTarget = $this->resolveItemOfferTarget($item);

            return [
                'order_item_id'        => $item->id,
                'product_id'           => $item->product_id,
                'product_name'         => $item->product?->name ?? 'N/A',
                'product_image'        => $item->product?->image ?? '',
                'business_owner_id'    => $item->business_owner_id,
                'business_name'        => $businessName,
                'shop_avatar'          => $item->businessOwner?->avatar ?? null,
                'latitude'             => $item->businessOwner?->latitude ?? null,
                'longitude'            => $item->businessOwner?->longitude ?? null,
                'quantity'             => (int) $item->quantity,
                'base_unit_price'      => (float) ($item->base_unit_price ?? $itemUnitPrice),
                'final_unit_price'     => $itemUnitPrice,
                'line_discount_amount' => (float) ($item->line_discount_amount ?? 0),
                'price'                => (float) ($itemUnitPrice * $item->quantity),
                'offer_target_type'    => $offerTarget['offer_target_type'],
                'offer_target_name'    => $offerTarget['offer_target_name'],
                'extras'               => $extras,
                'source_type'          => 'product',
            ];
        })->values()->toArray();

        // ----- Pack items stored as a single row (source_type='pack') -----
        $newPackItems = $orderItems->where('source_type', 'pack');
        if ($newPackItems->isNotEmpty()) {
            $packIds = $newPackItems->pluck('source_id')->unique()->toArray();
            $packs = \App\Models\Pack::with(['items.listing.product', 'businessOwner'])
                ->whereIn('id', $packIds)
                ->get()
                ->keyBy('id');

            foreach ($newPackItems as $packRow) {
                $pack = $packs->get($packRow->source_id);
                if (!$pack) continue;

                $items = [];
                foreach ($pack->items as $packItem) {
                    $listing = $packItem->listing;
                    if (!$listing || !$listing->is_active) continue;
                    $product   = $listing->product;
                    $unitPrice = (float) ($packItem->snapshot_price ?? $listing->base_price);
                    $qty       = (int) $packItem->quantity;
                    $items[] = [
                        'order_item_id'        => $packRow->id,
                        'product_id'           => $product?->id,
                        'product_name'         => $product?->name ?? 'N/A',
                        'product_image'        => $product?->image ?? '',
                        'shop_avatar'          => $pack->businessOwner?->avatar ?? null,
                        'base_unit_price'      => $unitPrice,
                        'final_unit_price'     => $unitPrice,
                        'line_discount_amount' => 0,
                        'unit_price'           => $unitPrice,
                        'price'                => $unitPrice,
                    ];
                }

                $packBaseUnitPrice = (float) ($packRow->base_unit_price ?? $pack->pack_price ?? 0);
                $packQuantity = (int) ($packRow->quantity ?? 1);

                $formatted[] = [
                    'source_type'       => 'pack',
                    'pack_id'           => $pack->id,
                    'pack_name'         => $pack->name,
                    'pack_image'        => $pack->image ?? '',
                    'pack_price'        => (float) ($pack->pack_price ?? $packBaseUnitPrice),
                    'business_owner_id' => $pack->business_owner_id,
                    'business_name'     => $pack->businessOwner?->business_name ?? 'N/A',
                    'quantity'          => $packQuantity,
                    'pack_total_price'  => $packBaseUnitPrice * $packQuantity,
                    'shop_avatar'       => $pack->businessOwner?->avatar ?? null,
                    'items'             => $items,
                ];
            }
        }

        // ----- Pack items stored per component (source_type='pack_item') — legacy backward compat -----
        $packOrderItems = $orderItems->where('source_type', 'pack_item');
        if ($packOrderItems->isNotEmpty()) {
            $packItemIds = $packOrderItems->pluck('source_id')->unique()->toArray();
            $packItemModels = \App\Models\PackItem::with('pack.businessOwner')
                ->whereIn('id', $packItemIds)
                ->get()
                ->keyBy('id');

            $packGroups = [];
            foreach ($packOrderItems as $item) {
                $packItemModel = $packItemModels->get($item->source_id);
                if (!$packItemModel) continue;

                $packId = $packItemModel->pack_id;
                $pack   = $packItemModel->pack;

                if (!isset($packGroups[$packId])) {
                    $packGroups[$packId] = [
                        'source_type'       => 'pack',
                        'pack_id'           => $packId,
                        'pack_name'         => $pack?->name ?? 'N/A',
                        'pack_image'        => $pack?->image ?? '',
                        'pack_price'        => (float) ($pack?->pack_price ?? 0),
                        'business_owner_id' => $pack?->business_owner_id,
                        'business_name'     => $pack?->businessOwner?->business_name ?? 'N/A',
                        'quantity'          => 1,
                        'pack_total_price'  => (float) ($pack?->pack_price ?? 0),
                        'shop_avatar'       => $pack?->businessOwner?->avatar ?? null,
                        'items'             => [],
                    ];
                }

                $itemUnitPrice = (float) ($item->final_unit_price ?? $item->price);
                $componentQtyPerPack = max(1, (int) ($packItemModel->quantity ?? 1));
                $derivedPackQty = max(1, (int) round(((int) $item->quantity) / $componentQtyPerPack));
                $packGroups[$packId]['quantity'] = max((int) $packGroups[$packId]['quantity'], $derivedPackQty);
                $packGroups[$packId]['pack_total_price'] =
                    (float) $packGroups[$packId]['pack_price'] * (int) $packGroups[$packId]['quantity'];

                $packGroups[$packId]['items'][] = [
                    'order_item_id'        => $item->id,
                    'product_id'           => $item->product_id,
                    'product_name'         => $item->product?->name ?? 'N/A',
                    'product_image'        => $item->product?->image ?? '',
                    'shop_avatar'          => $item->businessOwner?->avatar ?? $pack?->businessOwner?->avatar ?? null,
                    'base_unit_price'      => (float) ($item->base_unit_price ?? $itemUnitPrice),
                    'final_unit_price'     => $itemUnitPrice,
                    'line_discount_amount' => (float) ($item->line_discount_amount ?? 0),
                    'unit_price'           => $itemUnitPrice,
                    'price'                => $itemUnitPrice,
                ];
            }

            $formatted = array_merge($formatted, array_values($packGroups));
        }

        return $formatted;
    }

    protected function resolveItemOfferTarget(\App\Models\Order_Items $item): array
    {
        if (!$item->applied_offer_id || !$item->appliedOffer) {
            return ['offer_target_type' => null, 'offer_target_name' => null];
        }

        $targets = $item->appliedOffer->targets;

        if ($targets->isEmpty()) {
            return ['offer_target_type' => 'owner', 'offer_target_name' => null];
        }

        foreach ($targets as $target) {
            if ($target->target_type === 'listing'
                && $item->owner_product_listing_id
                && (int) $target->target_id === (int) $item->owner_product_listing_id
            ) {
                return ['offer_target_type' => 'listing', 'offer_target_name' => $item->product?->name];
            }

            if ($target->target_type === 'category') {
                $name = $item->product?->category?->name
                    ?? \App\Models\Category::find($target->target_id)?->name;
                return ['offer_target_type' => 'category', 'offer_target_name' => $name];
            }

            if ($target->target_type === 'owner') {
                return ['offer_target_type' => 'owner', 'offer_target_name' => null];
            }
        }

        return ['offer_target_type' => null, 'offer_target_name' => null];
    }

    protected function collectShopAvatars($orderItems): array
    {
        if ($orderItems instanceof \Illuminate\Database\Eloquent\Collection) {
            $orderItems->loadMissing(['businessOwner']);
        }

        return $orderItems
            ->map(fn($item) => $item->businessOwner?->avatar)
            ->filter(fn($avatar) => !empty($avatar))
            ->unique()
            ->values()
            ->toArray();
    }
}
