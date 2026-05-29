<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class FeatureFlag extends Model
{
    protected $fillable = [
        'key',
        'value',
        'label',
        'description',
        'group',
    ];

    protected $casts = [
        'value' => 'boolean',
    ];
}
