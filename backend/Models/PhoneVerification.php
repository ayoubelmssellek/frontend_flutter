<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use App\Models\User;

class PhoneVerification extends Model
{
    use HasFactory;

    protected $fillable = [
        'user_id',
        'purpose', // registration, password_reset
        'number_phone',
        'verification_code',
        'expires_at',
        'firebase_uid',
        'old_phone',
    ];

    public function user()
    {
        return $this->belongsTo(User::class);
    }
}
