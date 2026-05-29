<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use App\Models\User;

class FeatureRequest  extends Model
{
    protected $fillable = [
        'description',
    ];


    public function user()
    {
        return $this->belongsTo(User::class);
    }
}
