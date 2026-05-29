<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class OwnerProductListing extends Model
{
    use HasFactory;

    protected $fillable = [
        'business_owner_id',
        'product_id',
        'base_price',
        'is_active',
    ];

    protected $casts = [
        'base_price' => 'float',
        'is_active' => 'boolean',
    ];

    public function businessOwner()
    {
        return $this->belongsTo(Business_Owner::class, 'business_owner_id');
    }

    public function product()
    {
        return $this->belongsTo(Product::class);
    }

    public function packItems()
    {
        return $this->hasMany(PackItem::class);
    }
}
