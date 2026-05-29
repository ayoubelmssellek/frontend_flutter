<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Pack extends Model
{
    use HasFactory;

    protected $fillable = [
        'business_owner_id',
        'name',
        'description',
        'image',
        'pack_price',
        'is_active',
        'starts_at',
        'ends_at',
        'share_url',
    ];

    protected $casts = [
        'pack_price' => 'float',
        'is_active' => 'boolean',
        'starts_at' => 'datetime',
        'ends_at' => 'datetime',
    ];

    public function businessOwner()
    {
        return $this->belongsTo(Business_Owner::class, 'business_owner_id');
    }

    public function items()
    {
        return $this->hasMany(PackItem::class);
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
