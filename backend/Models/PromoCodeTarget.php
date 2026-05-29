<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class PromoCodeTarget extends Model
{
    use HasFactory;

    protected $fillable = [
        'promo_code_id',
        'target_type',
        'target_id',
    ];

    public function promoCode()
    {
        return $this->belongsTo(PromoCode::class);
    }
}
