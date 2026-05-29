<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use App\Models\User;
use App\Models\Review;
use App\Models\Order;

class Delivery_Driver extends Model
{
    use HasFactory;
    protected $table = 'delivery_drivers';

    protected $fillable = [
        'user_id',
        'avatar',
        'fcm_token',
        'avg_rating',
        'is_active',
    ];

    public function user()
    {
        return $this->belongsTo(User::class);
    }


        public function reviews()
    {
        return $this->hasMany(Review::class, 'driver_id');
    }

    public function orders() {
        return $this->hasMany(Order::class, 'delivery_driver_id');
    }

    public function orderCancellations()
    {
        return $this->morphMany(OrderCancellation::class, 'cancellable');
    }
}