<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class ScheduledNotificationRecipient extends Model
{
    protected $fillable = [
        'notification_id',
        'client_id',
        'delivered_at',
        'read_at',
    ];

    protected $casts = [
        'delivered_at' => 'datetime',
        'read_at' => 'datetime',
    ];

    public function notification()
    {
        return $this->belongsTo(ScheduledNotification::class, 'notification_id');
    }

    public function client()
    {
        return $this->belongsTo(Client::class, 'client_id');
    }
}
