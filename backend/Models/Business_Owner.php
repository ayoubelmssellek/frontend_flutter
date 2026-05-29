<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use App\Models\User;
use App\Models\Business_Type;
use App\Models\Category;
use App\Models\Product;
use App\Models\OwnerProductListing;
use App\Models\Offer;
use App\Models\Pack;
use App\Models\PromoCode;
use App\Models\Subcategory;

class Business_Owner extends Model
{
    use HasFactory;
    protected $table = 'business_owners';

    protected $fillable = [
        'user_id',
        'business_name',
        'description',
        'avatar',
        'cover_image',
        'location',
        'opening_time',
        'closing_time',
        'rating',
        'business_type_id',
        'is_active',
        'is_available',
        'latitude',
        'longitude',
    ];

    public function user()
    {
        return $this->belongsTo(User::class);
    }

    public function businessType()
    {
        return $this->belongsTo(Business_Type::class, 'business_type_id');
    }

    public function categories()
    {
        return $this->belongsToMany(Category::class, 'business_owner_category', 'business_owner_id', 'category_id');
    }

    public function subcategories()
    {
        return $this->belongsToMany(Subcategory::class, 'business_owner_subcategory', 'business_owner_id', 'subcategory_id');
    }


    public function products() {
        return $this->belongsToMany(Product::class,'business_owner_product','business_owner_id','product_id');
    }

    public function listings()
    {
        return $this->hasMany(OwnerProductListing::class, 'business_owner_id');
    }

    public function offers()
    {
        return $this->hasMany(Offer::class, 'business_owner_id');
    }

    public function packs()
    {
        return $this->hasMany(Pack::class, 'business_owner_id');
    }

    public function promoCodes()
    {
        return $this->hasMany(PromoCode::class, 'business_owner_id');
    }

    public function isOpenNow()
    {
        if (!$this->opening_time || !$this->closing_time) {
            return false; // إذا لم يكن وقت العمل مسجلاً
        }

        $now = now()->format('H:i');

        // إذا كان وقت الإغلاق بعد منتصف الليل (مثلاً يغلق 02:00)
        if ($this->closing_time < $this->opening_time) {
            return ($now >= $this->opening_time || $now <= $this->closing_time);
        }

        return ($now >= $this->opening_time && $now <= $this->closing_time);
    }


      public function reviews()
    {
        return $this->hasMany(Review::class, 'owner_id');
    }

}