<?php

namespace App\Services;

use App\Models\Pack;

class PackService
{
    public function getValidatedPack(int $packId, int $businessOwnerId): ?Pack
    {
        return Pack::query()
            ->with(['items.listing.product'])
            ->activeNow()
            ->where('id', $packId)
            ->where('business_owner_id', $businessOwnerId)
            ->first();
    }

    public function explodePackLines(Pack $pack, int $packQuantity = 1): array
    {
        $lines = [];

        foreach ($pack->items as $item) {
            $listing = $item->listing;

            if (!$listing || !$listing->is_active) {
                continue;
            }

            $unitPrice = (float) ($item->snapshot_price ?? $listing->base_price);
            $quantity = (int) $item->quantity;

            $lines[] = [
                'product_id' => $listing->product_id,
                'business_owner_id' => $pack->business_owner_id,
                'owner_product_listing_id' => $listing->id,
                'category_id' => $listing->product?->category_id,
                'quantity' => $quantity,
                'unit_price' => $unitPrice,
                'source_type' => 'pack_item',
                'source_id' => $item->id,
                'pack_id' => $pack->id,
                'pack_name' => $pack->name,
            ];
        }

        return $lines;
    }
}
