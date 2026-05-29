<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class PackItem extends Model
{
    use HasFactory;

    protected $fillable = [
        'pack_id',
        'owner_product_listing_id',
        'quantity',
        'snapshot_price',
    ];

    protected $casts = [
        'quantity' => 'integer',
        'snapshot_price' => 'float',
    ];

    public function pack()
    {
        return $this->belongsTo(Pack::class);
    }

    public function listing()
    {
        return $this->belongsTo(OwnerProductListing::class, 'owner_product_listing_id');
    }
}
