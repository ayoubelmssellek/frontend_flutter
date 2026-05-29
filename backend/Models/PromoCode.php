<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class PromoCode extends Model
{
    use HasFactory;

    protected $fillable = [
        'code',
        'business_owner_id',
        'name',
        'discount_type',
        'discount_value',
        'max_discount_amount',
        'min_order_subtotal',
        'usage_limit_total',
        'usage_limit_per_user',
        'starts_at',
        'ends_at',
        'is_active',
        'first_order_only',
        'share_url',
        'created_by',
    ];

    protected $casts = [
        'discount_value' => 'float',
        'max_discount_amount' => 'float',
        'min_order_subtotal' => 'float',
        'usage_limit_total' => 'integer',
        'usage_limit_per_user' => 'integer',
        'is_active' => 'boolean',
        'first_order_only' => 'boolean',
        'starts_at' => 'datetime',
        'ends_at' => 'datetime',
    ];

    public function businessOwner()
    {
        return $this->belongsTo(Business_Owner::class, 'business_owner_id');
    }

    public function targets()
    {
        return $this->hasMany(PromoCodeTarget::class);
    }

    public function redemptions()
    {
        return $this->hasMany(PromoCodeRedemption::class);
    }

    public function scopeActiveNow($query)
    {
        return $query
            ->where('is_active', true)
            ->where(function ($q) {
                $q->whereNull('starts_at')->orWhere('starts_at', '<=', now());
            })
            ->where(function ($q) {
                $q->whereNull('ends_at')->orWhere('ends_at', '>=', now());
            });
    }
}
