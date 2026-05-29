<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use App\Models\Client;
use App\Models\Delivery_Driver;
use App\Models\Notification;
use App\Models\Order_Items;
use App\Models\OrderCancellation;
use App\Models\OrderLocation;
use App\Models\PromoCodeRedemption;
class Order extends Model
{
  use HasFactory;
  protected $fillable = [
        'order_id',
        'client_id',
        'delivery_driver_id',
        'order_location_id',
        'status',
        'total_price',
        'subtotal_price',
        'discount_amount',
        'delivery_fee',
        'service_fee',
        'pricing_meta',
        'additional_notes',
        'address',
        'latitude',
        'longitude',
    ];

    protected $casts = [
        'total_price' => 'float',
        'subtotal_price' => 'float',
        'discount_amount' => 'float',
        'delivery_fee' => 'float',
        'service_fee' => 'float',
        'pricing_meta' => 'array',
    ];
    public function client() {
        return $this->belongsTo(Client::class);
    }

    public function deliveryDriver() {
        return $this->belongsTo(Delivery_Driver::class, 'delivery_driver_id');
    }

    public function notifications() {
        return $this->hasMany(Notification::class);
    }

    public function items() {
        return $this->hasMany(Order_Items::class);
    }

  public function mainItems()
   {
    return $this->hasMany(Order_Items::class)->where('is_main', true);
   }
   
    public function cancellation()
    {
        return $this->hasOne(OrderCancellation::class);
    }
    
    
      public function location()
      {
          return $this->belongsTo(OrderLocation::class, 'order_location_id');
      }

      public function promoCodeRedemptions()
      {
          return $this->hasMany(PromoCodeRedemption::class);
      }
   
   
       // In Order model
    public static function boot()
    {
        parent::boot();
    
        static::retrieved(function ($order) {
            if ($order->status === 'pending' && 
                $order->created_at->addHours(24)->isPast()) {
                $order->status = 'cancelled';
                $order->save();
            }
        });
    }

}