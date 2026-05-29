<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use App\Models\User;
use App\Models\Order;

class Client extends Model
{
    use HasFactory;

    protected $fillable = [
        'user_id',
        'address',
        'fcm_token',
    ];

    public function user()
    {
        return $this->belongsTo(User::class);
    }

    public function orders() {
        return $this->hasMany(Order::class);
    }

    public function reviews() {
        return $this->hasMany(Review::class);
    }
    
    public function scheduledNotificationRecipients()
    {
        return $this->hasMany(ScheduledNotificationRecipient::class, 'client_id');
    }

    public function orderCancellations()
    {
        return $this->morphMany(OrderCancellation::class, 'cancellable');
    }

}
