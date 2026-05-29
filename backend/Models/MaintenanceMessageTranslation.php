<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class MaintenanceMessageTranslation extends Model
{
    protected $fillable = [
        'app_version_id',
        'language',
        'message',
    ];

    public function appVersion()
    {
        return $this->belongsTo(AppVersion::class);
    }
}
