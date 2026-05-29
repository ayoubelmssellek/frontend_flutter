<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use App\Models\User;

class Role extends Model
{
    use HasFactory;

    protected $fillable = [
        'name', // مثال: client, delivery_driver , business_owner , admin, super_admin
    ];

    public function users()
    {
        return $this->hasMany(User::class);
    }
}
