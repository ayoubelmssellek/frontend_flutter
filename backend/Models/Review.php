<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use App\Models\Client;
use App\Models\Delivery_Driver;
use App\Models\Business_Owner;

class Review extends Model
{
    use HasFactory;

    protected $fillable = [
        'client_id',
        'driver_id',
        'owner_id',
        'rating',
        'comment',
    ];

    // العلاقة مع المستخدم
    public function client()
    {
        return $this->belongsTo(Client::class);
    }

    public function driver()
    {
        return $this->belongsTo(Delivery_Driver::class,'driver_id');
    }

    public function owner()
    {
        return $this->belongsTo(Business_Owner::class,'owner_id');
    }
}