<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Subcategory extends Model
{
    use HasFactory;

    protected $fillable = [
        'business_type_id',
        'name',
        'language',
        'image',
        'is_active',
    ];

    protected $casts = [
        'is_active' => 'boolean',
    ];

    public function businessType()
    {
        return $this->belongsTo(Business_Type::class, 'business_type_id');
    }

    public function businessOwners()
    {
        return $this->belongsToMany(Business_Owner::class, 'business_owner_subcategory', 'subcategory_id', 'business_owner_id');
    }

    public function translations()
    {
        return $this->hasMany(SubcategoryTranslation::class);
    }
}
