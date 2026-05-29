<?php

namespace App\Services;

use App\Models\PromoCode;
use App\Models\PromoCodeRedemption;
use App\Models\User;

class PromoCodeService
{
    public function validateAndResolve(?string $code, User $user, float $subtotal, array $ownerIds = []): array
    {
        if (!$code) {
            return ['valid' => false, 'message' => 'Promo code is required'];
        }

        $promo = PromoCode::query()
            ->activeNow()
            ->whereRaw('LOWER(code) = ?', [strtolower($code)])
            ->first();

        if (!$promo) {
            return ['valid' => false, 'message' => 'Promo code is invalid or expired'];
        }

        if (!is_null($promo->business_owner_id) && !in_array((int) $promo->business_owner_id, $ownerIds, true)) {
            return ['valid' => false, 'message' => 'Promo code does not apply to selected store'];
        }

        if (!is_null($promo->min_order_subtotal) && $subtotal < (float) $promo->min_order_subtotal) {
            return ['valid' => false, 'message' => 'Order does not meet minimum subtotal for this promo'];
        }

        if (!is_null($promo->usage_limit_total)) {
            $usedTotal = PromoCodeRedemption::where('promo_code_id', $promo->id)->count();
            if ($usedTotal >= (int) $promo->usage_limit_total) {
                return ['valid' => false, 'message' => 'Promo code usage limit reached'];
            }
        }

        if (!is_null($promo->usage_limit_per_user)) {
            $usedByUser = PromoCodeRedemption::where('promo_code_id', $promo->id)
                ->where('user_id', $user->id)
                ->count();

            if ($usedByUser >= (int) $promo->usage_limit_per_user) {
                return ['valid' => false, 'message' => 'Promo code usage limit reached for this user'];
            }
        }

        if ($promo->first_order_only) {
            $hasOrders = $user->client ? $user->client->orders()->exists() : false;
            if ($hasOrders) {
                return ['valid' => false, 'message' => 'Promo code is valid for first order only'];
            }
        }

        return [
            'valid' => true,
            'promo_code' => $promo,
            'message' => 'Promo code is valid',
        ];
    }

    public function calculateDiscount(PromoCode $promoCode, float $subtotal): float
    {
        if ($subtotal <= 0) {
            return 0.0;
        }

        if ($promoCode->discount_type === 'percent') {
            $discount = ($subtotal * (float) $promoCode->discount_value) / 100;
        } else {
            $discount = (float) $promoCode->discount_value;
        }

        if (!is_null($promoCode->max_discount_amount)) {
            $discount = min($discount, (float) $promoCode->max_discount_amount);
        }

        return (float) round(min($discount, $subtotal));
    }

    public function markRedeemed(PromoCode $promoCode, User $user, int $orderId, float $discount): PromoCodeRedemption
    {
        return PromoCodeRedemption::create([
            'promo_code_id' => $promoCode->id,
            'user_id' => $user->id,
            'order_id' => $orderId,
            'discount_amount' => $discount,
            'redeemed_at' => now(),
        ]);
    }
}
