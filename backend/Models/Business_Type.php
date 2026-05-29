<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use App\Models\Business_Owner;

class Business_Type extends Model 
{
    use HasFactory;
    
    protected $table = 'business_types';


    protected $fillable = [
        'type_name',
        'type_image',
    ];

    public function businessOwners()
    {
        return $this->hasMany(Business_Owner::class, 'business_type_id');
    }

    public function categories()
    {
        return $this->hasMany(Category::class, 'business_type_id');
    }

    public function subcategories()
    {
        return $this->hasMany(Subcategory::class, 'business_type_id');
    }
}