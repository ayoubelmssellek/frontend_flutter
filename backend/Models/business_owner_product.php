<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class business_owner_product extends Model
{
    protected $table = 'business_owner_product';

    protected $fillable = [
        'business_owner_id',
        'product_id',
    ];
}