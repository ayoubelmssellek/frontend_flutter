<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class OrderLocation extends Model
{
    use HasFactory;

    protected $fillable = [
        'location_name',
        'address',
        'latitude',
        'longitude',
        'building_name',
        'floor',
        'location_notes'
    ];

    public function getLocationNameAttribute()
    {
        return $this->attributes['location_name'] ?? null;
    }

    public function setLocationNameAttribute($value): void
    {
        $this->attributes['location_name'] = $value;
    }

    // علاقة مع الـ Orders
    public function orders()
    {
        return $this->hasMany(Order::class);
    }
}