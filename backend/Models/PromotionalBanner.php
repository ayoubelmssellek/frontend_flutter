<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use App\Models\Business_Owner;

class PromotionalBanner extends Model
{
    protected $fillable = [
        'store_id',
        'image_url',
        'language',
        'active',
        'display_order',
        'starts_at',
        'ends_at',
    ];

    protected $casts = [
        'active' => 'boolean',
        'starts_at' => 'datetime',
        'ends_at' => 'datetime',
    ];

    /**
     * Scope a query to only include active banners for a given language.
     */
    public function scopeActiveForLanguage($query, $language, $storeId = null)
    {
        return $query->where('language', $language)
                     ->where('active', true)
                     ->when($storeId, function ($q) use ($storeId) {
                         $q->where(function ($storeQuery) use ($storeId) {
                             $storeQuery->whereNull('store_id')
                                ->orWhere('store_id', $storeId);
                         });
                     }, function ($q) {
                         $q->whereNull('store_id');
                     })
                     ->where(function ($q) {
                         $q->whereNull('starts_at')->orWhere('starts_at', '<=', now());
                     })
                     ->where(function ($q) {
                         $q->whereNull('ends_at')->orWhere('ends_at', '>=', now());
                     })
                     ->orderBy('display_order');
    }

    public function store()
    {
        return $this->belongsTo(Business_Owner::class, 'store_id');
    }

    public function isCurrentlyActive()
    {
        $now = now();
        return $this->active &&
               ($this->starts_at === null || $this->starts_at <= $now) &&
               ($this->ends_at === null || $this->ends_at >= $now);
    }

    
}
