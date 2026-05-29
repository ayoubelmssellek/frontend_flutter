<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model; 
use Illuminate\Database\Eloquent\Factories\HasFactory;
use App\Models\Business_Owner;
use App\Models\Product;

class Category extends Model
{
  use HasFactory;
    protected $fillable = [
        'name',
        'business_type_id',
    ];


    public function products() {
        return $this->hasMany(Product::class);
    }

    public function businessOwners()
    {
        return $this->belongsToMany(Business_Owner::class, 'business_owner_category', 'category_id', 'business_owner_id');
    }
    public function businessType()
    {
        return $this->belongsTo(Business_Type::class);
    }
    public function parentCategories() // parentCategories
    {
        return $this->belongsToMany(Category::class, 'parents_categories', 'child_category_id', 'parent_category_id');
    }
    public function childCategories()
    {
        return $this->belongsToMany(Category::class, 'parents_categories', 'parent_category_id', 'child_category_id');
    }

}

