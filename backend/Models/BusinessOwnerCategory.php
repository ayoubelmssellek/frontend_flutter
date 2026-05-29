<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class BusinessOwnerCategory extends Model
{
    protected $table = 'business_owner_category';

    protected $fillable = [
        'business_owner_id',
        'category_id',
    ];
}
