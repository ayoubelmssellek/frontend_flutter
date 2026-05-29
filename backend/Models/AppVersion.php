<?php
// app/Models/AppVersion.php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class AppVersion extends Model
{
    protected $fillable = [
        'platform',
        'version',
        'build_number',
        'force_update',
        'release_notes',
        'update_url',
        'is_active',
        'maintenance_mode',
        'maintenance_bypass_version',
        'maintenance_bypass_build_number',
    ];

    protected $casts = [
        'force_update' => 'boolean',
        'is_active' => 'boolean',
        'maintenance_mode' => 'boolean',
    ];

    public function maintenanceMessageTranslations()
    {
        return $this->hasMany(MaintenanceMessageTranslation::class);
    }

    // Get latest active version for a platform
    public static function getLatestVersion($platform)
    {
        return self::where('platform', $platform)
            ->where('is_active', true)
            ->orderBy('created_at', 'desc')
            ->first();
    }
}