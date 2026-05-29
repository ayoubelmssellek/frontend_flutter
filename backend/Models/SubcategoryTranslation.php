<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class SubcategoryTranslation extends Model
{
    protected $fillable = [
        'subcategory_id',
        'language',
        'name',
        'image',
    ];

    public function subcategory()
    {
        return $this->belongsTo(Subcategory::class);
    }
}
