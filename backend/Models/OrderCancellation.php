<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class OrderCancellation extends Model
{
    use HasFactory;

    protected $fillable = [
        'order_id',
        'cancellable_id',
        'cancellable_type',
        'reason',
        'cancelled_at',
    ];

    public function order()
    {
        return $this->belongsTo(Order::class);
    }

    public function cancellable()
    {
        return $this->morphTo();
    }
}
