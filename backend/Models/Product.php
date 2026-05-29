<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use App\Models\Business_Owner;
use App\Models\Category;
use App\Models\OrderItem;
use App\Models\OwnerProductListing;

class Product extends Model
{
  use HasFactory;
    protected $fillable = [
        'name',
        'image',
        'price',
        'category_id',
    ];

   

    public function category() {
        return $this->belongsTo(Category::class);
    }

    public function orderItems() {
        return $this->hasMany(OrderItem::class);
    }
    public function businessOwners() {
        return $this->belongsToMany(Business_Owner::class, 'business_owner_product', 'product_id', 'business_owner_id');
    }

    public function listings()
    {
        return $this->hasMany(OwnerProductListing::class);
    }
}

