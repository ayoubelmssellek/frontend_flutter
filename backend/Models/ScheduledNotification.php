<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ScheduledNotification extends Model
{
    protected $fillable = [
        'title',
        'body',
        'image',
        'store_id',
        'send_at',
        'data',
        'sent'
    ];

    protected $casts = [
        'send_at' => 'datetime',
        'data' => 'array'
    ];

    public function recipients()
    {
        return $this->hasMany(ScheduledNotificationRecipient::class, 'notification_id');
    }

    public function store()
    {
        return $this->belongsTo(Business_Owner::class, 'store_id');
    }
}
