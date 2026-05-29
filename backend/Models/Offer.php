<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Offer extends Model
{
    use HasFactory;

    protected $fillable = [
        'business_owner_id',
        'name',
        'type',
        'value',
        'starts_at',
        'ends_at',
        'priority',
        'combinable',
        'is_active',
        'share_url',
        'created_by',
    ];

    protected $casts = [
        'value' => 'float',
        'priority' => 'integer',
        'combinable' => 'boolean',
        'is_active' => 'boolean',
        'starts_at' => 'datetime',
        'ends_at' => 'datetime',
    ];

    public function businessOwner()
    {
        return $this->belongsTo(Business_Owner::class, 'business_owner_id');
    }

    public function targets()
    {
        return $this->hasMany(OfferTarget::class);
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
