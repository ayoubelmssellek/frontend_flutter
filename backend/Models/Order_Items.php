<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use App\Models\Order;
use App\Models\Product;
use App\Models\Business_Owner;
use App\Models\Order_Items;
use App\Models\OwnerProductListing;
use App\Models\Offer;

class Order_Items extends Model
{
    use HasFactory;

    protected $table = 'order_items';
    protected $fillable = [
        'order_id',
        'product_id',
        'business_owner_id', // جديد
        'owner_product_listing_id',
        'source_type',
        'source_id',
        'quantity',
        'price',
        'base_unit_price',
        'final_unit_price',
        'line_discount_amount',
        'applied_offer_id',
        'is_main',
        'parent_item_id'
    ];

    protected $casts = [
        'price' => 'float',
        'base_unit_price' => 'float',
        'final_unit_price' => 'float',
        'line_discount_amount' => 'float',
    ];

    public function order() {
        return $this->belongsTo(Order::class);
    }

    public function product() {
        return $this->belongsTo(Product::class);
    }

    public function businessOwner() {
        return $this->belongsTo(Business_Owner::class);
    }

    public function listing()
    {
        return $this->belongsTo(OwnerProductListing::class, 'owner_product_listing_id');
    }

    public function appliedOffer()
    {
        return $this->belongsTo(Offer::class, 'applied_offer_id');
    }

    public function extras()
    {
        return $this->hasMany(Order_Items::class, 'parent_item_id');
    }

    public function parent()
    {
        return $this->belongsTo(Order_Items::class, 'parent_item_id');
    }

}
