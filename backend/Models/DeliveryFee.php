<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class DeliveryFee extends Model
{
    protected $fillable = [
        'base_delivery_fee',
        'additional_shop_fee',
        'service_fee',
    ];

    protected $casts = [
        'base_delivery_fee' => 'float',
        'additional_shop_fee' => 'float',
        'service_fee' => 'float',
    ];
}
