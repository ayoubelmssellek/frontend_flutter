<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class OfferTarget extends Model
{
    use HasFactory;

    protected $fillable = [
        'offer_id',
        'target_type',
        'target_id',
    ];

    public function offer()
    {
        return $this->belongsTo(Offer::class);
    }

    public function category()
    {
        return $this->belongsTo(Category::class, 'target_id');
    }

    public function ownerProductListing()
    {
        return $this->belongsTo(OwnerProductListing::class, 'target_id');
    }

    public function pack()
    {
        return $this->belongsTo(Pack::class, 'target_id');
    }

    public function businessOwner()
    {
        return $this->belongsTo(Business_Owner::class, 'target_id');
    }
}
