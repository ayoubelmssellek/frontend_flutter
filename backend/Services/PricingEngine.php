<?php

namespace App\Services;

use App\Models\Category;
use App\Models\Offer;
use App\Models\OwnerProductListing;

class PricingEngine
{
    public function applyBestItemOffer(float $baseLineTotal, array $context): array
    {
        $listingId = $context['listing_id'] ?? null;
        $categoryId = $context['category_id'] ?? null;
        $ownerId = $context['business_owner_id'] ?? null;

        if (!$ownerId) {
            return [
                'discount'           => 0.0,
                'offer_id'           => null,
                'final_line_total'   => $baseLineTotal,
                'offer_target_type'  => null,
                'offer_target_name'  => null,
            ];
        }

        $offers = Offer::query()
            ->activeNow()
            ->where(function ($q) use ($ownerId) {
                $q->whereNull('business_owner_id')->orWhere('business_owner_id', $ownerId);
            })
            ->whereIn('type', ['percent', 'fixed'])
            ->with('targets')
            ->orderBy('priority')
            ->get();

        $bestDiscount    = 0.0;
        $bestOfferId     = null;
        $bestTargetType  = null;
        $bestTargetId    = null;

        foreach ($offers as $offer) {
            $targetInfo = $this->offerTargetsContext($offer, $listingId, $categoryId, $ownerId);
            if (!$targetInfo['matches']) {
                continue;
            }

            $discount = $this->calculateDiscount($offer->type, (float) $offer->value, $baseLineTotal);

            if ($discount > $bestDiscount) {
                $bestDiscount   = $discount;
                $bestOfferId    = $offer->id;
                $bestTargetType = $targetInfo['target_type'];
                $bestTargetId   = $targetInfo['target_id'];
            }
        }

        $roundedFinal = (float) round(max(0, $baseLineTotal - $bestDiscount));

        return [
            'discount'          => $baseLineTotal - $roundedFinal,
            'offer_id'          => $bestOfferId,
            'final_line_total'  => $roundedFinal,
            'offer_target_type' => $bestTargetType,
            'offer_target_name' => $bestTargetType ? $this->resolveTargetName($bestTargetType, $bestTargetId) : null,
        ];
    }

    private function offerTargetsContext(Offer $offer, ?int $listingId, ?int $categoryId, int $ownerId): array
    {
        if ($offer->targets->isEmpty()) {
            return ['matches' => true, 'target_type' => 'owner', 'target_id' => $ownerId];
        }

        foreach ($offer->targets as $target) {
            if ($target->target_type === 'owner' && (int) $target->target_id === $ownerId) {
                return ['matches' => true, 'target_type' => 'owner', 'target_id' => $ownerId];
            }

            if ($target->target_type === 'listing' && $listingId && (int) $target->target_id === $listingId) {
                return ['matches' => true, 'target_type' => 'listing', 'target_id' => $listingId];
            }

            if ($target->target_type === 'category' && $categoryId && (int) $target->target_id === $categoryId) {
                return ['matches' => true, 'target_type' => 'category', 'target_id' => $categoryId];
            }
        }

        return ['matches' => false, 'target_type' => null, 'target_id' => null];
    }

    private function resolveTargetName(string $type, ?int $id): ?string
    {
        if (!$id) return null;

        if ($type === 'listing') {
            $listing = OwnerProductListing::with('product')->find($id);
            return $listing?->product?->name;
        }

        if ($type === 'category') {
            return Category::find($id)?->name;
        }

        return null;
    }

    private function calculateDiscount(string $type, float $value, float $amount): float
    {
        if ($amount <= 0) {
            return 0.0;
        }

        $discount = 0.0;

        if ($type === 'percent') {
            $discount = ($amount * $value) / 100;
        } elseif ($type === 'fixed') {
            $discount = $value;
        }

        return min($discount, $amount);
    }
}
